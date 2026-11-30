from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):

    dependencies = [
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
        ('questions', '0005_message_translations'),
    ]

    operations = [
        migrations.CreateModel(
            name='ModerationReceipt',
            fields=[
                ('id', models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name='ID')),
                ('question_updated_at', models.DateTimeField()),
                ('consulted_at', models.DateTimeField(auto_now=True)),
                ('moderator', models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name='moderation_receipts', to=settings.AUTH_USER_MODEL)),
                ('question', models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name='moderation_receipts', to='questions.question')),
            ],
            options={
                'constraints': [
                    models.UniqueConstraint(fields=('moderator', 'question'), name='unique_moderator_question_receipt'),
                ],
            },
        ),
    ]
