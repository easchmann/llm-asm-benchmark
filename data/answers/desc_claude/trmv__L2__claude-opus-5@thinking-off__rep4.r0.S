    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
# y = L * x, L lower triangular (row-major, n x n), only j <= i used.

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    movq    %rsi, %r8           # row pointer = L
    xorq    %r9, %r9            # i = 0
    # row stride in bytes = n*8
    movq    %rdi, %r10
    shlq    $3, %r10            # r10 = n*8

.Lrow_loop:
    # Row i: dot product of L[i][0..i] with x[0..i]  -> length m = i+1
    leaq    1(%r9), %r11        # m = i+1
    xorq    %rbx, %rbx          # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0 # acc (ymm0 low)
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    # main loop: 16 elements at a time
    movq    %r11, %rbp
    andq    $-16, %rbp          # rbp = m rounded down to multiple of 16
    jz      .Lskip16

.Lloop16:
    vmovupd (%r8,%rbx,8), %ymm4
    vmovupd 32(%r8,%rbx,8), %ymm5
    vmovupd 64(%r8,%rbx,8), %ymm6
    vmovupd 96(%r8,%rbx,8), %ymm7
    vmulpd  (%rdx,%rbx,8), %ymm4, %ymm4
    vmulpd  32(%rdx,%rbx,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%rbx,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%rbx,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rbx
    cmpq    %rbp, %rbx
    jb      .Lloop16

.Lskip16:
    # combine accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # 4 at a time
    movq    %r11, %rbp
    andq    $-4, %rbp
    cmpq    %rbp, %rbx
    jae     .Lskip4

.Lloop4:
    vmovupd (%r8,%rbx,8), %ymm4
    vmulpd  (%rdx,%rbx,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rbx
    cmpq    %rbp, %rbx
    jb      .Lloop4

.Lskip4:
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail
    cmpq    %r11, %rbx
    jae     .Lstore

.Lloop1:
    vmovsd  (%r8,%rbx,8), %xmm4
    vmulsd  (%rdx,%rbx,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rbx
    cmpq    %r11, %rbx
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)

    addq    %r10, %r8           # next row
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
