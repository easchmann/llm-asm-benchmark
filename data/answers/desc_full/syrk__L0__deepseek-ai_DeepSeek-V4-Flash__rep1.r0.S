    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
# rdx = C, rcx = A
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Compute n*n and n*m for addressing
    movq    %rdi, %r8          # r8 = n
    imulq   %rdi, %r8          # r8 = n*n
    movq    %rdi, %r9
    imulq   %rsi, %r9          # r9 = n*m

    # Preserve alpha and beta
    vmovsd  %xmm0, -8(%rbp)
    vmovsd  %xmm1, -16(%rbp)

    # Load beta into all lanes for scalar loop use
    vbroadcastsd -16(%rbp), %ymm10   # ymm10 = beta (for vector ops)

    # Outer loop over rows i
    xorl    %r10d, %r10d       # i = 0
.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # Address of C[i][0]
    movq    %r10, %r11
    imulq   %rdi, %r11         # r11 = i*n
    leaq    (%rdx,%r11,8), %r12   # r12 = &C[i][0]

    # First, scale C[i][j] for j=0..i by beta
    xorl    %r13d, %r13d       # j = 0
.Lscale_loop:
    cmpq    %r10, %r13
    jg      .Lscale_done
    vmovsd  (%r12,%r13,8), %xmm0
    vmulsd  -16(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r13,8)
    incq    %r13
    jmp     .Lscale_loop
.Lscale_done:

    # Now the k loop: for k=0..m-1
    xorl    %r14d, %r14d       # k = 0
.Lk_loop:
    cmpq    %rsi, %r14
    jge     .Lk_done

    # Load A[i*m + k] scalar alpha multiplier
    movq    %r10, %r15
    imulq   %rsi, %r15
    addq    %r14, %r15
    vmovsd  (%rcx,%r15,8), %xmm1    # xmm1 = A[i][k]
    vbroadcastsd %xmm1, %ymm11      # ymm11 = A[i][k] for vector

    # Load alpha
    vmovsd  -8(%rbp), %xmm12
    vbroadcastsd %xmm12, %ymm12     # ymm12 = alpha

    # Inner j loop: j=0..i
    xorl    %r13d, %r13d       # j = 0
.Lj_loop:
    cmpq    %r10, %r13
    jg      .Lj_done

    # Load A[j][k]
    movq    %r13, %r15
    imulq   %rsi, %r15
    addq    %r14, %r15
    vmovsd  (%rcx,%r15,8), %xmm13    # xmm13 = A[j][k]

    # accumulate C[i][j] += alpha * A[i][k] * A[j][k]
    vmovsd  (%r12,%r13,8), %xmm0     # C[i][j]
    vmulsd  %xmm13, %xmm11, %xmm14   # A[i][k] * A[j][k]
    vmulsd  -8(%rbp), %xmm14, %xmm14 # * alpha
    vaddsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r13,8)

    incq    %r13
    jmp     .Lj_loop
.Lj_done:

    incq    %r14
    jmp     .Lk_loop
.Lk_done:

    incq    %r10
    jmp     .Lrow_loop
.Ldone:

    # Restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
