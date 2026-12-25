import SwiftUI
import GoogleMobileAds

/// An ad laid out like a title's card: its picture, headline and text, a button, and an "Ad" label.
/// Taps go through Google's view, which also puts its AdChoices mark in the top right corner.
struct AdCard: UIViewRepresentable {
    let ad: NativeAd

    func makeUIView(context: Context) -> NativeAdView {
        let view = NativeAdView()

        // Google needs at least 120 points each way for video.
        let media = MediaView()
        media.contentMode = .scaleAspectFill
        media.clipsToBounds = true
        media.layer.cornerRadius = 9

        let badge = UILabel()
        badge.text = " Ad "
        badge.font = .systemFont(ofSize: 11, weight: .bold)
        badge.textColor = UIColor(Theme.onGlow)
        badge.backgroundColor = UIColor(Theme.verdict(.ok))
        badge.layer.cornerRadius = 4
        badge.clipsToBounds = true

        let headline = UILabel()
        headline.font = .systemFont(ofSize: 15, weight: .bold)
        headline.textColor = .white
        headline.numberOfLines = 2

        let body = UILabel()
        body.font = .systemFont(ofSize: 12)
        body.textColor = UIColor(Theme.text2)
        body.numberOfLines = 1

        let button = UIButton(type: .custom)
        button.titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
        button.setTitleColor(UIColor(Theme.onGlow), for: .normal)
        button.backgroundColor = UIColor(Theme.accentText)
        button.layer.cornerRadius = 15
        button.isUserInteractionEnabled = false  // so Google's view gets the tap

        for v in [media, badge, headline, body, button] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let left = media.trailingAnchor
        let right = view.trailingAnchor
        NSLayoutConstraint.activate([
            media.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 7),
            media.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            media.widthAnchor.constraint(equalToConstant: 120),
            media.heightAnchor.constraint(equalToConstant: 120),
            badge.leadingAnchor.constraint(equalTo: left, constant: 12),
            badge.topAnchor.constraint(equalTo: media.topAnchor, constant: 3),
            headline.leadingAnchor.constraint(equalTo: left, constant: 12),
            headline.trailingAnchor.constraint(lessThanOrEqualTo: right, constant: -12),
            headline.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 4),
            body.leadingAnchor.constraint(equalTo: left, constant: 12),
            body.trailingAnchor.constraint(lessThanOrEqualTo: right, constant: -12),
            body.topAnchor.constraint(equalTo: headline.bottomAnchor, constant: 2),
            button.leadingAnchor.constraint(equalTo: left, constant: 12),
            button.trailingAnchor.constraint(equalTo: right, constant: -12),
            button.bottomAnchor.constraint(equalTo: media.bottomAnchor),
            button.heightAnchor.constraint(equalToConstant: 30),
        ])
        view.mediaView = media
        view.headlineView = headline
        view.bodyView = body
        view.callToActionView = button
        return view
    }

    func updateUIView(_ view: NativeAdView, context: Context) {
        guard view.nativeAd !== ad else { return }
        view.mediaView?.mediaContent = ad.mediaContent
        (view.headlineView as? UILabel)?.text = ad.headline
        (view.bodyView as? UILabel)?.text = ad.body
        (view.callToActionView as? UIButton)?.setTitle(ad.callToAction, for: .normal)
        view.callToActionView?.isHidden = ad.callToAction == nil
        // Last, so everything above is in place when Google's view takes over.
        view.nativeAd = ad
    }
}
