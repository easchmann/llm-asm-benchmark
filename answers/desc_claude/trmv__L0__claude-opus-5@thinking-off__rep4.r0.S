    .text
    .globl trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    # row pointer = L
    movq    %rsi, %r8               # r8 = &L[i*n]
    xorq    %r9, %r9                # r9 = i

.Lrow_loop:
    # length of this row's dot product = i+1
    leaq    1(%r9), %r10            # r10 = len = i+1

    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1

    xorq    %r11, %r11              # j = 0

    # ---- 8-wide unrolled main loop ----
    movq    %r10, %rax
    andq    $-8, %rax               # rax = len rounded down to multiple of 8
    jz      .Ltail4_check

.Lloop8:
    vmovupd (%r8,%r11,8), %ymm2
    vmovupd 32(%r8,%r11,8), %ymm3
    vmovupd (%rdx,%r11,8), %ymm4
    vmovupd 32(%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
    cmpq    %rax, %r11
    jb      .Lloop8

.Ltail4_check:
    vaddpd  %ymm1, %ymm0, %ymm0     # fold the two accumulators

    # ---- 4-wide step ----
    movq    %r10, %rax
    subq    %r11, %rax              # remaining elements
    cmpq    $4, %rax
    jb      .Ltail1_check

    vmovupd (%r8,%r11,8), %ymm2
    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11

.Ltail1_check:
    # horizontal sum of ymm0 -> xmm0 (scalar in low lane)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %r10, %r11
    jae     .Lstore

.Lloop1:
    vmovsd  (%r8,%r11,8), %xmm2
    vmovsd  (%rdx,%r11,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r10, %r11
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)

    # advance to next row
    leaq    (%r8,%rdi,8), %r8
    addq    $1, %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
