#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>

class QNetworkAccessManager;
class QNetworkReply;

// 「AI 解析」这条备用通道：把从 PDF 里抠出来的文字丢给大模型，让它吐 JSON。
//
// 走的是 OpenAI 那套 /chat/completions 格式，现在只用 DeepSeek 一家：
// 接口地址和模型名写死在下面，用户只需要填自己的 API Key。
//
// 配置走 QSettings（注册表 HKCU\Software\pony\CourseTable），**不写进项目目录**，
// 所以不会跟着代码一起推上 GitHub。
class AiImporter : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString apiBase READ apiBase WRITE setApiBase NOTIFY configChanged)
    Q_PROPERTY(QString apiKey READ apiKey WRITE setApiKey NOTIFY configChanged)
    Q_PROPERTY(QString model READ model WRITE setModel NOTIFY configChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY configChanged)

public:
    explicit AiImporter(QObject *parent = nullptr);

    QString apiBase() const { return m_apiBase; }
    void setApiBase(const QString &value);

    QString apiKey() const { return m_apiKey; }
    void setApiKey(const QString &value);

    QString model() const { return m_model; }
    void setModel(const QString &value);

    // 填了 Key 就算配好了
    bool configured() const { return !m_apiKey.trimmed().isEmpty(); }

    // 把整理好的课表文字交给模型。结果异步走 succeeded / failed。
    void parse(const QString &timetableText);

    // 把课表图片直接发给模型识别（多模态）。imageDataUrls 是 data: 协议的
    // base64 图，由 imageToDataUrl 生成。结果同样走 succeeded / failed。
    void parseImage(const QString &prompt, const QStringList &imageDataUrls);

    // 图片读成 data: 协议的 base64 串（导课 / 对话附件都用），读不出返回空。
    static QString imageToDataUrl(const QString &filePath);

    // 导课提示词。forImage=true 时是给「直接看图片」的模型看的版本。
    static QString importPrompt(bool forImage);

signals:
    void configChanged();
    // courses 里每个 map 的字段和 CourseModel::replaceAll 要的一致
    void succeeded(const QVariantList &courses, int maxWeek);
    void failed(const QString &reason);

private:
    void store();
    void handleReply(QNetworkReply *reply);
    // parse / parseImage 共用的发请求逻辑：userParts 是「一条多模态用户消息」的内容
    void postParse(const QJsonArray &userParts);
    // 配置键前缀。固定一家，前缀留着只是为了让老存档里的 ai/p1/* 还能读到。
    QString keyPrefix() const;

    QNetworkAccessManager *m_net = nullptr;
    QString m_apiBase;
    QString m_apiKey;
    QString m_model;
};
