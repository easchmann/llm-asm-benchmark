    .text
    .globl trmv
    .type trmv, @function

// void trmv(long n, const double *L, const double *x, double *y)
// rdi = n, rsi = L, rdx = x, rcx = y
//
// y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx

    xorq    %r8, %r8            // i = 0
    movq    %rsi, %r9           // row = L + i*n

.Lrow:
    leaq    1(%r8), %r10        // len = i + 1

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %r11, %r11          // j = 0

    // ---- 8-wide main loop ----
    movq    %r10, %rbx
    andq    $-8, %rbx
    jz      .Ltail4

.Lloop8:
    vmovupd (%r9,%r11,8), %ymm3
    vmovupd 32(%r9,%r11,8), %ymm4
    vmulpd  (%rdx,%r11,8), %ymm3, %ymm3
    vmulpd  32(%rdx,%r11,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %r11
    cmpq    %rbx, %r11
    jb      .Lloop8

.Ltail4:
    vaddpd  %ymm2, %ymm1, %ymm1

    // ---- 4-wide step ----
    movq    %r10, %rbx
    andq    $-4, %rbx
    cmpq    %rbx, %r11
    jae     .Lreduce

.Lloop4:
    vmovupd (%r9,%r11,8), %ymm3
    vmulpd  (%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %r11
    cmpq    %rbx, %r11
    jb      .Lloop4

.Lreduce:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm0

    // ---- scalar remainder (0..3 elements) ----
    cmpq    %r10, %r11
    jae     .Lstore

.Lloop1:
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  (%rdx,%r11,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r10, %r11
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r9,%rdi,8), %r9   // row += n
    addq    $1, %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
    popq    %rbx
.Ldone:
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
