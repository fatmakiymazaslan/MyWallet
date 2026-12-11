# MyWallet — Bütçe Takibi

**MyWallet**, kişisel bütçe yönetimi ile ticari hesap takibini tek bir iOS uygulamasında birleştiren yerel öncelikli bir finans uygulamasıdır. Proje, fikir aşamasından tasarım, geliştirme, test, TestFlight ve App Store yayın sürecine kadar uçtan uca geliştirilmiştir.

## Proje Özeti

Uygulama; gelir, gider, ödeme, alacak, borç ve birikim kayıtlarını sade bir arayüz üzerinden yönetmeyi amaçlar. Kişisel ve ticari kullanım senaryoları ayrı cüzdan deneyimleriyle sunulur.

## Öne Çıkan Özellikler

- Kişisel cüzdanda gelir ve gider takibi
- Ticari cüzdanda alacak, borç, tahsilat ve ödeme yönetimi
- Sabit gider, taksit, kredi ve tek seferlik ödeme kayıtları
- Aylık bakiye özeti ve gelir-gider daire grafiği
- Yaklaşan ve geciken ödemeler için takvim ve bildirimler
- Ödenmemiş giderlerin otomatik listelenmesi
- Birikim hedefleri ve ilerleme takibi
- PDF ve CSV rapor dışa aktarma
- Karanlık ve aydınlık tema
- Türkçe, İngilizce ve Almanca dil desteği
- Face ID / Touch ID / cihaz parolası ile uygulama kilidi
- Yedekleme ve geri yükleme

## Teknik Altyapı

- **Dil:** Swift
- **Arayüz:** SwiftUI
- **Veri katmanı:** SwiftData ve cihaz içi yerel saklama
- **Mimari yaklaşım:** MVVM
- **Grafikler:** Swift Charts
- **Bildirimler:** UserNotifications
- **Güvenlik:** LocalAuthentication
- **Kişi seçimi:** ContactsUI
- **Minimum hedef:** iOS 17+

## Teknik Yaklaşım

- Uygulama hesap veya backend gerektirmeyen **local-first** bir yapı kullanır.
- Finansal kayıtlar geliştirici sunucusuna gönderilmeden cihazda saklanır.
- Dil değişiminde mevcut bildirim kayıtları korunur ve yeni bildirimler seçilen dile göre oluşturulur.
- Para tutarları uzun olduğunda arayüz bozulmaması için tek satırda otomatik ölçeklenir.
- Tema, dil, bildirim, güvenlik ve veri yönetimi ayarları uygulama genelinde merkezi olarak yönetilir.
- Birim testleri ve UI testleriyle veri aktarımı, bakiye hesaplama, rapor dışa aktarma ve temel kullanıcı akışları doğrulanır.

## Öğrenme ve Geliştirme Süreci

Bu proje, **BTK Akademi Swift eğitimi** kapsamında edinilen bilgilerin gerçek bir ürüne dönüştürülmesi amacıyla geliştirilmiştir. SwiftUI, SwiftData, yerel veri yönetimi, bildirimler, grafikler, uygulama güvenliği ve App Store yayın süreci konularında pratik deneyim kazandırmıştır.

Yaz stajı sürecinde mentörlüğü ve teknik yönlendirmeleri için bilgisayar mühendisi **Sait Orhan’a** teşekkür ederim.

## App Store ve Destek

MyWallet, App Store’da **MyWallet: Bütçe Takibi** adıyla yayınlanmıştır.

- [Destek sayfası](https://fatmakiymazaslan.github.io/my-wallet-support/support.html)
- [Gizlilik politikası](https://fatmakiymazaslan.github.io/my-wallet-support/privacy-policy.html)

## Gizlilik

MyWallet kullanıcı hesabı oluşturmaz. Finansal kayıtlar cihaz üzerinde tutulur; uygulama reklam, takip veya geliştirici sunucusunda finansal veri saklama amacıyla tasarlanmamıştır.

## Lisans

Bu proje kişisel portföy amacıyla paylaşılmıştır. Kaynak kodunun, tasarımın veya uygulama varlıklarının izinsiz şekilde ticari olarak yeniden kullanılması yasaktır.
