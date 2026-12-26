    .text
    .globl mvt
    .type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    # Build gather index vector {0, n, 2n, 3n} in the red zone
    movq    $0, -32(%rsp)
    movq    %rdi, -24(%rsp)
    leaq    (%rdi,%rdi), %rax
    movq    %rax, -16(%rsp)
    addq    %rdi, %rax
    movq    %rax, -8(%rsp)
    vmovdqu -32(%rsp), %ymm15

    # ---------------- Part 1: x1 += A * y_1 ----------------
    xorq    %r10, %r10                  # i = 0
.L1:
    leaq    4(%r10), %rax
    cmpq    %rdi, %rax
    jg      .L1r                        # fewer than 4 rows remain
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11          # r11 = &A[i*n]
    vmovupd (%rsi,%r10,8), %ymm0        # acc = x1[i..i+3]
    xorl    %eax, %eax                  # j = 0
.L1j:
    vpcmpeqd    %ymm14, %ymm14, %ymm14  # full mask
    vxorpd      %ymm1, %ymm1, %ymm1
    vgatherqpd  %ymm14, (%r11,%ymm15,8), %ymm1   # A[i+k][j], k=0..3
    vbroadcastsd (%rcx,%rax,8), %ymm2   # y_1[j]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r11
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1j
    vmovupd %ymm0, (%rsi,%r10,8)
    addq    $4, %r10
    jmp     .L1

.L1r:                                   # remaining rows, scalar
    cmpq    %rdi, %r10
    jge     .L2start
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11
    vmovsd  (%rsi,%r10,8), %xmm0
    xorl    %eax, %eax
.L1rj:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1rj
    vmovsd  %xmm0, (%rsi,%r10,8)
    incq    %r10
    jmp     .L1r

    # ---------------- Part 2: x2 += A^T * y_2 ----------------
.L2start:
    xorq    %r10, %r10                  # j = 0
    movq    %r9, %r11                   # r11 = &A[j*n]
.L2j:
    vbroadcastsd (%r8,%r10,8), %ymm2    # y_2[j]
    xorl    %eax, %eax                  # i = 0
.L2i:
    leaq    4(%rax), %rcx
    cmpq    %rdi, %rcx
    jg      .L2s
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .L2i
.L2s:
    cmpq    %rdi, %rax
    jge     .L2n
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .L2s
.L2n:
    leaq    (%r11,%rdi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jl      .L2j

    vzeroupper
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
