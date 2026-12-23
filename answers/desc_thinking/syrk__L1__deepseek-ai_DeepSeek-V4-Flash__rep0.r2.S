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

    # Load alpha and beta into ymm registers for vector operations
    vbroadcastsd %xmm0, %ymm8        # ymm8 = alpha repeated 4 times
    vbroadcastsd %xmm1, %ymm9        # ymm9 = beta repeated 4 times

    xorq    %r15, %r15               # i = 0
.Lrow_loop:
    cmpq    %rdi, %r15
    jge     .Lend

    # r12 = i * n   (row offset for C)
    movq    %r15, %r12
    imulq   %rdi, %r12
    leaq    (%rdx,%r12,8), %r13      # r13 = &C[i][0]

    # r14 = i * m   (row offset for A)
    movq    %r15, %r14
    imulq   %rsi, %r14
    leaq    (%rcx,%r14,8), %r14      # r14 = &A[i][0]

    xorq    %rbx, %rbx               # j = 0
.Lcol_loop:
    cmpq    %r15, %rbx
    jg      .Lnext_row               # only j <= i

    # r10 = j * m   (row offset for A)
    movq    %rbx, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10      # r10 = &A[j][0]

    # Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2      # acc = 0.0
    xorq    %r11, %r11               # k = 0

.Ldot_loop:
    cmpq    %rsi, %r11
    jge     .Ldot_done

    # Process 4 elements at a time if possible
    leaq    4(%r11), %rax
    cmpq    %rsi, %rax
    jg      .Ldot_scalar_remainder

    vmovupd (%r14,%r11,8), %ymm3     # load A[i][k..k+3]
    vmovupd (%r10,%r11,8), %ymm4     # load A[j][k..k+3]
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %r11
    jmp     .Ldot_loop

.Ldot_scalar_remainder:
    # Scalar loop for remaining elements (0-3)
    vmovsd  (%r14,%r11,8), %xmm3
    vmovsd  (%r10,%r11,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Ldot_scalar_remainder

.Ldot_done:
    # Sum the 4 lanes of ymm2 (if we used vector path)
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm3             # xmm3 = dot (scalar)

    # Now compute C[i][j] = beta * C[i][j] + alpha * dot
    movsd   (%r13,%rbx,8), %xmm4     # C[i][j]
    vmulsd  %xmm9, %xmm4, %xmm4     # beta * C[i][j]  (xmm9 holds beta)
    vmulsd  %xmm8, %xmm3, %xmm3     # alpha * dot (xmm8 holds alpha)
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, (%r13,%rbx,8)

    incq    %rbx
    jmp     .Lcol_loop

.Lnext_row:
    incq    %r15
    jmp     .Lrow_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
