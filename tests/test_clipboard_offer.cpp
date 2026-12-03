#include <QClipboard>
#include <QGuiApplication>
#include <QMimeData>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QtTest/QTest>
#include <memory>

class ClipboardOffer : public QMimeData {
public:
    explicit ClipboardOffer(int &reads) : reads(reads) {}
    QStringList formats() const override { return {QStringLiteral("text/plain")}; }

protected:
    QVariant retrieveData(const QString &, QMetaType) const override {
        ++reads;
        return QStringLiteral("Offered text");
    }

private:
    int &reads;
};

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    if (argc != 2)
        return 2;
    QQmlEngine engine;
    int reads = 0;
    QQmlComponent native(&engine);
    native.setData("import QtQuick; TextInput {}", QUrl());
    {
        std::unique_ptr<QObject> input(native.create());
        if (!input)
            return 3;
        app.clipboard()->setMimeData(new ClipboardOffer(reads));
        app.processEvents();
    }
    QQmlComponent safe(&engine, QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
    std::unique_ptr<QObject> input(safe.create());
    if (!input) {
        qCritical() << safe.errors();
        return 5;
    }
    reads = 0;
    app.clipboard()->setMimeData(new ClipboardOffer(reads));
    app.processEvents();
    if (reads)
        return 6;
    QQuickWindow window;
    auto *editor = qobject_cast<QQuickItem *>(input.get());
    if (!editor)
        return 7;
    window.resize(400, 160);
    editor->setParentItem(window.contentItem());
    editor->setSize(QSizeF(400, 160));
    editor->setProperty("text", QStringLiteral("unchanged"));
    editor->setProperty("multiline", true);
    window.show();
    app.processEvents();
    if (app.clipboard()->supportsSelection()) {
        int selectionReads = 0;
        QQmlComponent nativeEditor(&engine);
        nativeEditor.setData("import QtQuick; TextEdit { text: 'unchanged' }", QUrl());
        std::unique_ptr<QObject> nativeObject(nativeEditor.create());
        auto *nativeItem = qobject_cast<QQuickItem *>(nativeObject.get());
        if (!nativeItem)
            return 10;
        nativeItem->setParentItem(window.contentItem());
        nativeItem->setSize(QSizeF(400, 160));
        nativeItem->setZ(1);
        app.processEvents();
        app.clipboard()->setMimeData(new ClipboardOffer(selectionReads), QClipboard::Selection);
        const QPoint point(20, 10);
        QTest::mouseClick(&window, Qt::MiddleButton, Qt::NoModifier, point);
        if (!selectionReads)
            return 11;
        nativeObject.reset();
        selectionReads = 0;
        app.clipboard()->setMimeData(new ClipboardOffer(selectionReads), QClipboard::Selection);
        QTest::mouseClick(&window, Qt::MiddleButton, Qt::NoModifier, point);
        QTest::mousePress(&window, Qt::LeftButton, Qt::NoModifier, point);
        // A left-button grab can bypass an overlay that only accepts middle clicks.
        QTest::mouseClick(&window, Qt::MiddleButton, Qt::NoModifier, point);
        QTest::mouseClick(&window, Qt::MiddleButton, Qt::NoModifier, point);
        QTest::mouseRelease(&window, Qt::LeftButton, Qt::NoModifier, point);
        QTest::mousePress(&window, Qt::LeftButton, Qt::NoModifier, point);
        QTest::mousePress(&window, Qt::MiddleButton, Qt::NoModifier, point);
        QTest::mouseRelease(&window, Qt::LeftButton, Qt::NoModifier, point);
        QTest::mouseRelease(&window, Qt::MiddleButton, Qt::NoModifier, point);
        app.clipboard()->clear(QClipboard::Selection);
        if (selectionReads || editor->property("text").toString() != QStringLiteral("unchanged"))
            return 8;
        fprintf(stderr, "Primary-selection paste regression passed\n");
    } else {
        fprintf(stderr, "Primary-selection regression requires a selection-capable platform\n");
        if (qEnvironmentVariableIsSet("REQUIRE_PRIMARY_SELECTION"))
            return 9;
    }
    // Drop the offer while its read counter is still alive.
    app.clipboard()->clear();
    return 0;
}
