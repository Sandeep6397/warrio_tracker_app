import 'policy_document_view.dart';

const List<PolicySection> privacyPolicySections = [
  PolicySection('Introduction', [
    PolicyBlock(
      paragraphs: [
        'Welcome to Warrio Tracker ("we," "our," or "us"). Your privacy is '
            'important to us. This Privacy Policy explains how Warrio '
            'Tracker collects, uses, stores, and protects your information '
            'when you use our mobile application (the "App").',
        'By using Warrio Tracker, you agree to the collection and use of '
            'information in accordance with this policy.',
      ],
    ),
  ]),
  PolicySection('Information We Collect', [
    PolicyBlock(
      heading: 'A. Information You Provide Directly',
      paragraphs: [
        'When you use Warrio Tracker to organize your products and '
            'warranties, you may enter or upload:',
      ],
      points: [
        PolicyPoint(
          'Your name, email address and profile photo from the Google '
          'account you sign in with. The App uses this to identify your '
          'account and keep each account\'s data separate on your device.',
          label: 'Account Information',
        ),
        PolicyPoint(
          'Product names, brands, categories, models, serial/IMEI numbers, '
          'seller/store names, purchase dates and descriptions.',
          label: 'Product Details',
        ),
        PolicyPoint(
          'Warranty types (Manufacturer, Extended, Motor, Insurance, '
          'Service, etc.), providers, start dates, expiration dates, and '
          'custom notes.',
          label: 'Warranty & Coverage Information',
        ),
        PolicyPoint(
          'Product photos, purchase invoices, receipts and warranty '
          'documents you capture with your camera or choose from your '
          'device.',
          label: 'Photos, Receipts & Documents',
        ),
        PolicyPoint(
          'Custom notes, categories, and service dates you log for your '
          'products.',
          label: 'Maintenance & Repair Notes',
        ),
        PolicyPoint(
          'If you choose to send feedback, the message you write and, only '
          'if you tick the option, your app version and device platform.',
          label: 'Feedback',
        ),
      ],
    ),
    PolicyBlock(
      heading: 'B. Permissions We Request',
      paragraphs: [
        'Depending on the features you choose to use, the App may request '
            'access to:',
      ],
      points: [
        PolicyPoint(
          'To take photos of products, receipts and warranty documents.',
          label: 'Camera',
        ),
        PolicyPoint(
          'To attach existing images or documents, and to save exported '
          'files to your Downloads folder.',
          label: 'Photo Library / Files & Storage',
        ),
        PolicyPoint(
          'To send reminders before your warranties expire. Reminders are '
          'scheduled on your device; no push notification server is used.',
          label: 'Notifications',
        ),
      ],
    ),
    PolicyBlock(
      heading: 'C. Automatically Collected Information',
      paragraphs: [
        'Warrio Tracker does not include analytics, advertising or crash '
            'reporting tools, and does not collect usage data or device '
            'identifiers.',
      ],
    ),
  ]),
  PolicySection(
    'How We Use Your Information',
    [
      PolicyBlock(
        paragraphs: ['We use your information strictly to:'],
        points: [
          PolicyPoint(
            'Store, organize, display, and calculate expiration timelines '
            'for your products and warranties.',
            label: 'Provide Core Functionality',
          ),
          PolicyPoint(
            'Extract text (such as dates, store names, or product titles) '
            'from receipts when you start a scan. Scanning runs entirely on '
            'your device using Google ML Kit; images are not uploaded.',
            label: 'Receipt Scanning (OCR)',
          ),
          PolicyPoint(
            'Notify you when a warranty is approaching its end date based '
            'on your reminder preferences.',
            label: 'Send Expiry Reminders',
          ),
          PolicyPoint(
            'Back up and restore your warranty vault using your own Google '
            'Drive, if you turn this on.',
            label: 'Google Drive Backup (optional)',
          ),
          PolicyPoint(
            'Read and respond to feedback you choose to send us.',
            label: 'Support',
          ),
        ],
      ),
    ],
    callout:
        'We do not sell, rent, or trade your personal information, '
        'product lists, or receipt documents to anyone.',
  ),
  PolicySection('Google User Data', [
    PolicyBlock(
      paragraphs: [
        'Warrio Tracker uses Google Sign-In and requests only the '
            'following access to your Google account:',
      ],
      points: [
        PolicyPoint(
          'Your name, email address and profile photo, used to sign you in '
          'and show your account in the App.',
          label: 'Basic profile',
        ),
        PolicyPoint(
          'Lets the App create, read and delete only the files it creates '
          'itself, in a "Warrio Tracker Backups" folder in your Drive. It '
          'cannot see any of your other Drive files. Used only for '
          'encrypted backup and restore that you turn on.',
          label: 'Google Drive (drive.file)',
        ),
        PolicyPoint(
          'Requested only when you tap Send Feedback, to send that one '
          'message from your account to $policyContactEmail. The App '
          'cannot read, search or delete any of your emails.',
          label: 'Gmail (gmail.send)',
        ),
      ],
      trailing: [
        'Google user data is used only to provide these user-facing '
            'features. It is never sold, never used for advertising, and '
            'never transferred to anyone else except as needed to provide '
            'these features, to comply with law, or with your consent. '
            'No human reads your data, except feedback you choose to send '
            'us.',
        'Warrio Tracker\'s use and transfer of information received from '
            'Google APIs will adhere to the Google API Services User Data '
            'Policy, including the Limited Use requirements.',
      ],
    ),
  ]),
  PolicySection('Data Storage, Security & Retention', [
    PolicyBlock(
      points: [
        PolicyPoint(
          'Your data is stored only on your device. We do not operate '
          'any servers and never receive your product or warranty data.',
          label: 'Storage',
        ),
        PolicyPoint(
          'Backups are encrypted on your device with AES-256-GCM before '
          'upload and stored in your own Google Drive. The encryption key '
          'is kept on your device and in your Drive backup folder so you '
          'can restore on a new phone. We cannot read your backups.',
          label: 'Google Drive Backups',
        ),
        PolicyPoint(
          'Files you export (ZIP, JSON, CSV or Text) are not encrypted. '
          'Keep them somewhere safe and share them only with people you '
          'trust.',
          label: 'Exports',
        ),
        PolicyPoint(
          'Your records remain on your device until you delete them. '
          'Deleting a warranty, note, photo, or product removes it from '
          'the device immediately. Backups in your Google Drive remain '
          'until you delete them in the App ("Turn off and delete '
          'backup") or in Google Drive.',
          label: 'Retention & Deletion',
        ),
      ],
    ),
  ]),
  PolicySection('Third-Party Services', [
    PolicyBlock(
      paragraphs: [
        'Warrio Tracker relies on Google services: Google Sign-In, Google '
            'Drive (optional backups), Gmail (optional feedback) and Google '
            'ML Kit (on-device receipt scanning). Your use of these is also '
            'subject to Google\'s Privacy Policy. The App uses no other '
            'third-party services.',
      ],
    ),
  ]),
  PolicySection('Your Privacy Rights & Choices', [
    PolicyBlock(
      paragraphs: ['You remain in full control of your data at all times:'],
      points: [
        PolicyPoint(
          'View, update, or export your product and warranty details '
          'anytime inside the App.',
          label: 'Access & Edit',
        ),
        PolicyPoint(
          'Delete individual photos, notes, warranties, or products, or '
          'erase everything with Settings › Delete All Data.',
          label: 'Delete Data',
        ),
        PolicyPoint(
          'Delete your Drive backups in the App or directly in Google '
          'Drive.',
          label: 'Delete Backups',
        ),
        PolicyPoint(
          'Disable camera, storage, or notification permissions anytime '
          'in your device settings, and remove Warrio Tracker\'s access '
          'to your Google account at myaccount.google.com/permissions.',
          label: 'Revoke Permissions',
        ),
      ],
    ),
  ]),
  PolicySection('Children\'s Privacy', [
    PolicyBlock(
      paragraphs: [
        'Warrio Tracker is not intended for children under the age of 13 '
            '(or the applicable age of digital consent in your '
            'jurisdiction). We do not knowingly collect personal '
            'information from children.',
      ],
    ),
  ]),
  PolicySection('Changes to This Privacy Policy', [
    PolicyBlock(
      paragraphs: [
        'We may update this Privacy Policy from time to time. If we make '
            'material changes, we will notify you by updating the "Last '
            'updated" date at the top of this policy or via an in-app '
            'notice.',
      ],
    ),
  ]),
  PolicySection('Contact Us', [
    PolicyBlock(
      paragraphs: [
        'If you have questions or requests regarding this Privacy Policy '
            'or your data, please contact us at:',
      ],
      points: [
        PolicyPoint(policyContactEmail, label: 'Email'),
        PolicyPoint(policyDeveloperName, label: 'Developer'),
      ],
    ),
  ]),
];

const List<PolicySection> termsOfServiceSections = [
  PolicySection('Acceptance of Terms', [
    PolicyBlock(
      paragraphs: [
        'By downloading, installing, or using Warrio Tracker ("the '
            'App"), you agree to be bound by these Terms of Service '
            '("Terms"). If you do not agree to these Terms, please do '
            'not use the App.',
      ],
    ),
  ]),
  PolicySection('Description of Service', [
    PolicyBlock(
      paragraphs: [
        'Warrio Tracker is a personal organization and tracking utility '
            'designed to help users store product details, manage '
            'warranty start and expiration dates, attach receipt images '
            'and documents, log service notes, receive expiration '
            'reminders, and optionally back up their data to their own '
            'Google Drive.',
      ],
    ),
  ]),
  PolicySection('User Accounts & Responsibilities', [
    PolicyBlock(
      points: [
        PolicyPoint(
          'You are responsible for maintaining the security of your '
          'device and your Google account.',
        ),
        PolicyPoint(
          'You are responsible for verifying the accuracy of all dates, '
          'durations, serial numbers, and receipt details entered into '
          'the App, especially when using automated receipt scanning '
          '(OCR).',
        ),
        PolicyPoint(
          'You agree not to use the App to store unlawful content or '
          'violate any applicable laws or third-party rights.',
        ),
      ],
    ),
  ]),
  PolicySection('No Guarantee of Warranty Coverage or Legal Advice', [
    PolicyBlock(
      points: [
        PolicyPoint(
          'Warrio Tracker is a record-keeping tool and does not issue, '
          'underwrite, extend, or guarantee any manufacturer warranty, '
          'extended protection plan, or insurance policy.',
          label: 'Informational & Organizational Tool Only',
        ),
        PolicyPoint(
          'Always refer to your official manufacturer documentation, '
          'retailer invoice, or protection plan provider for binding '
          'coverage terms, claim eligibility, and expiration rules.',
          label: 'Verify Official Terms',
        ),
        PolicyPoint(
          'Expiry reminders are scheduled on your device and depend on '
          'device settings, notification permissions, and battery '
          'optimization. You remain responsible for tracking critical '
          'warranty deadlines.',
          label: 'Notification Delivery',
        ),
      ],
    ),
  ]),
  PolicySection('User Content & Ownership', [
    PolicyBlock(
      points: [
        PolicyPoint(
          'You retain full ownership of all product records, photos, '
          'receipts, documents, and notes you add to Warrio Tracker ("User '
          'Content").',
          label: 'You Own Your Content',
        ),
        PolicyPoint(
          'Your User Content is stored on your device and, if you enable '
          'backups, in your own Google Drive. We do not receive or access '
          'it, except feedback you choose to send us.',
          label: 'Where It Lives',
        ),
      ],
    ),
  ]),
  PolicySection('Backups & Permanent Deletion', [
    PolicyBlock(
      points: [
        PolicyPoint(
          'Deleting a product, warranty, note, or attachment in the App '
          'is permanent and cannot be undone once confirmed.',
        ),
        PolicyPoint(
          'Data is stored only on your device. If you lose or reset your '
          'device without a Google Drive backup or an export, your data '
          'cannot be recovered.',
        ),
        PolicyPoint(
          'We recommend keeping original physical or external digital '
          'copies of critical high-value receipts and warranty '
          'certificates.',
        ),
      ],
    ),
  ]),
  PolicySection('Intellectual Property', [
    PolicyBlock(
      paragraphs: [
        'All App branding, interface designs, software code, icons, and '
            'graphics (excluding User Content) are the property of Warrio '
            'Tracker and its licensors and are protected by copyright and '
            'intellectual property laws. You may not copy, modify, '
            'reverse-engineer, or redistribute the App without prior '
            'written permission. Google, Google Drive and Gmail are '
            'trademarks of Google LLC.',
      ],
    ),
  ]),
  PolicySection('Disclaimer of Warranties', [
    PolicyBlock(
      paragraphs: [
        'The App is provided on an "AS IS" and "AS AVAILABLE" basis '
            'without warranties of any kind, whether express or implied, '
            'including implied warranties of merchantability, fitness for '
            'a particular purpose, or uninterrupted availability.',
      ],
    ),
  ]),
  PolicySection('Limitation of Liability', [
    PolicyBlock(
      paragraphs: [
        'To the maximum extent permitted by applicable law, Warrio '
            'Tracker and its developers shall not be liable for any '
            'indirect, incidental, special, or consequential damages, '
            'including missed warranty claims, expired coverage, or loss '
            'of data, arising out of or related to your use of the App.',
      ],
    ),
  ]),
  PolicySection('Termination', [
    PolicyBlock(
      paragraphs: [
        'You may stop using the App and delete your data at any time. We '
            'reserve the right to discontinue the App or suspend access if '
            'you violate these Terms or misuse the service.',
      ],
    ),
  ]),
  PolicySection('Governing Law', [
    PolicyBlock(
      paragraphs: [
        'These Terms shall be governed by and construed in accordance '
            'with the laws of India, without regard to its conflict of law '
            'provisions.',
      ],
    ),
  ]),
  PolicySection('Changes to These Terms', [
    PolicyBlock(
      paragraphs: [
        'We may revise these Terms from time to time. Continued use of '
            'the App after updated Terms are posted constitutes your '
            'acceptance of the revised Terms.',
      ],
    ),
  ]),
  PolicySection('Contact Information', [
    PolicyBlock(
      paragraphs: [
        'For support, feedback, or legal inquiries regarding these Terms '
            'of Service, contact:',
      ],
      points: [
        PolicyPoint(policyContactEmail, label: 'Email'),
        PolicyPoint(policyDeveloperName, label: 'Developer'),
      ],
    ),
  ]),
];
