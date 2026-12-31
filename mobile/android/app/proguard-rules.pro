# Room이 리플렉션으로 호출하는 WorkManager 데이터베이스 생성자를 보존해요.
-keep class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}
