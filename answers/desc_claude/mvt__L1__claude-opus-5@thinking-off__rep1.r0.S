    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n,            %rdi
#          double *x1,        %rsi
#          double *x2,        %rdx
#          const double *y_1, %rcx
#          const double *y_2, %r8
#          const double *A)   %r9

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r10          # n
    movq    %r9,  %r11          # A row pointer
    xorq    %rbx, %rbx          # i = 0

    # byte stride of one row = n*8
    movq    %r10, %r12
    shlq    $3, %r12            # rowbytes

.Lrow:
    # ---- per-row setup ----
    # s = 0 (vector accumulators), broadcast y_2[i]
    vxorpd  %xmm2, %xmm2, %xmm2
    vmovapd %ymm2, %ymm3
    vmovapd %ymm2, %ymm4
    vmovapd %ymm2, %ymm5

    vbroadcastsd (%r8,%rbx,8), %ymm6    # y2i

    xorq    %rbp, %rbp          # j = 0
    movq    %r10, %r13
    andq    $-16, %r13          # n rounded down to multiple of 16

    testq   %r13, %r13
    je      .Ltail4_setup

.Lj16:
    # load A[i][j .. j+15]
    vmovupd (%r11,%rbp,8),    %ymm8
    vmovupd 32(%r11,%rbp,8),  %ymm9
    vmovupd 64(%r11,%rbp,8),  %ymm10
    vmovupd 96(%r11,%rbp,8),  %ymm11

    # x1 accumulation: s += A * y_1
    vmovupd (%rcx,%rbp,8),    %ymm12
    vmovupd 32(%rcx,%rbp,8),  %ymm13
    vmovupd 64(%rcx,%rbp,8),  %ymm14
    vmovupd 96(%rcx,%rbp,8),  %ymm15
    vmulpd  %ymm12, %ymm8,  %ymm12
    vmulpd  %ymm13, %ymm9,  %ymm13
    vmulpd  %ymm14, %ymm10, %ymm14
    vmulpd  %ymm15, %ymm11, %ymm15
    vaddpd  %ymm12, %ymm2, %ymm2
    vaddpd  %ymm13, %ymm3, %ymm3
    vaddpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm15, %ymm5, %ymm5

    # x2 update: x2[j] += A * y2i
    vmulpd  %ymm6, %ymm8,  %ymm8
    vmulpd  %ymm6, %ymm9,  %ymm9
    vmulpd  %ymm6, %ymm10, %ymm10
    vmulpd  %ymm6, %ymm11, %ymm11
    vmovupd (%rdx,%rbp,8),    %ymm12
    vmovupd 32(%rdx,%rbp,8),  %ymm13
    vmovupd 64(%rdx,%rbp,8),  %ymm14
    vmovupd 96(%rdx,%rbp,8),  %ymm15
    vaddpd  %ymm8,  %ymm12, %ymm12
    vaddpd  %ymm9,  %ymm13, %ymm13
    vaddpd  %ymm10, %ymm14, %ymm14
    vaddpd  %ymm11, %ymm15, %ymm15
    vmovupd %ymm12, (%rdx,%rbp,8)
    vmovupd %ymm13, 32(%rdx,%rbp,8)
    vmovupd %ymm14, 64(%rdx,%rbp,8)
    vmovupd %ymm15, 96(%rdx,%rbp,8)

    addq    $16, %rbp
    cmpq    %r13, %rbp
    jb      .Lj16

.Ltail4_setup:
    # combine the four accumulators into ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    movq    %r10, %r13
    andq    $-4, %r13           # n rounded down to multiple of 4
    cmpq    %r13, %rbp
    jae     .Ltail1

.Lj4:
    vmovupd (%r11,%rbp,8),  %ymm8
    vmovupd (%rcx,%rbp,8),  %ymm12
    vmulpd  %ymm12, %ymm8, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2

    vmulpd  %ymm6, %ymm8, %ymm8
    vmovupd (%rdx,%rbp,8), %ymm13
    vaddpd  %ymm8, %ymm13, %ymm13
    vmovupd %ymm13, (%rdx,%rbp,8)

    addq    $4, %rbp
    cmpq    %r13, %rbp
    jb      .Lj4

.Ltail1:
    # horizontal sum of ymm2 -> xmm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2     # scalar sum in xmm2

    cmpq    %r10, %rbp
    jae     .Lrow_store

.Lj1:
    vmovsd  (%r11,%rbp,8), %xmm8
    vmovsd  (%rcx,%rbp,8), %xmm12
    vmulsd  %xmm12, %xmm8, %xmm12
    vaddsd  %xmm12, %xmm2, %xmm2

    vmulsd  %xmm6, %xmm8, %xmm8
    vmovsd  (%rdx,%rbp,8), %xmm13
    vaddsd  %xmm8, %xmm13, %xmm13
    vmovsd  %xmm13, (%rdx,%rbp,8)

    incq    %rbp
    cmpq    %r10, %rbp
    jb      .Lj1

.Lrow_store:
    vaddsd  (%rsi,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rbx,8)

    addq    %r12, %r11          # A += n*8
    incq    %rbx
    cmpq    %r10, %rbx
    jb      .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
