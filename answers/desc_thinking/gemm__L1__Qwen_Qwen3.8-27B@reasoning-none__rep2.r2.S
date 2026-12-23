    .file   "gemm.s"
    .globl  gemm
    .type   gemm, @function
    .align  16

    # void gemm(long ni, long nj, long nk, double alpha, double beta,
    #           double *C, const double *A, const double *B)

    .text
gemm:
    endbr64
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Parameters:
    #   rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    #   rcx=C, r8=A, r9=B
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %rbx      # rbx = nk

    # Save pointers to stack
    movq    %rcx, -16(%rbp)    # C
    movq    %r8,  -24(%rbp)    # A
    movq    %r9,  -32(%rbp)    # B

    # alpha in xmm0, beta in xmm1
    # Broadcast beta to ymm1 for vectorized scaling
    vbroadcastsd %xmm1, %ymm1

    xorl    %r11d, %r11d    # r11 = i = 0

.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    # --- Scale row i of C by beta ---
    movq    -16(%rbp), %r15    # r15 = C
    movq    %r11, %rax
    movq    %r13, %rdx
    mulq    %rdx              # rax = i * nj
    leaq    (%r15, %rax, 8), %rcx   # rcx = &C[i][0]

    # Scale using AVX2
    movq    %r13, %rdx        # rdx = nj
    movq    %rdx, %r14
    shrq    $2, %r14          # r14 = nj/4

    xorl    %eax, %eax        # eax = 0 (block index)
.Lscale_vec:
    cmpq    %r14, %rax
    jge     .Lscale_vec_done
    vmovupd (%rcx, %rax, 8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx, %rax, 8)
    incq    %rax
    jmp     .Lscale_vec
.Lscale_vec_done:

    # Handle remainder
    movq    %rdx, %r14
    andl    $3, %r14d
    leaq    (%rcx, %rax, 8), %rcx   # advance by 8 * block_count = 32 * (nj/4)
.Lscale_rem:
    testq   %r14, %r14
    jle     .Lscale_done
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %r14
    jmp     .Lscale_rem
.Lscale_done:

    # Precompute offsets for A and C rows
    movq    %r11, %rax
    movq    %rbx, %rdx
    mulq    %rdx              # rax = i * nk
    movq    %rax, %r14        # r14 = i*nk (offset into A row)

    movq    %r11, %rax
    movq    %r13, %rdx
    mulq    %rdx              # rax = i * nj
    movq    %rax, %r10        # r10 = i*nj (offset into C row)

    # --- Accumulate for k ---
    xorq    %rax, %rax        # rax = k = 0

.Lk_loop:
    cmpq    %rbx, %rax
    jge     .Lk_done

    # Load A[i][k]
    movq    -24(%rbp), %r15   # r15 = A
    leaq    (%r15, %r14, 8), %r15  # r15 = &A[i][0]
    leaq    (%r15, %rax, 8), %r15  # r15 = &A[i][k]
    vmovsd  0(%r15), %xmm2

    # factor = alpha * A[i][k], broadcast to YMM
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row base
    movq    -16(%rbp), %r15    # r15 = C
    leaq    (%r15, %r10, 8), %rcx   # rcx = &C[i][0]

    # B row base for row k
    movq    -32(%rbp), %r15   # r15 = B
    movq    %rax, %rdx
    movq    %r13, %rsi
    mulq    %rsi              # rdx = k * nj
    leaq    (%r15, %rdx, 8), %rdx   # rdx = &B[k][0]

    # Process 4 j's at a time
    movq    %r13, %r14
    shrq    $2, %r14          # r14 = nj/4

    xorl    %esi, %esi        # esi = 0 (block index for j)
.Linner_vec:
    cmpq    %r14, %rsi
    jge     .Linner_vec_done
    vmovupd (%rdx, %rsi, 8), %ymm0    # ymm0 = B[k][j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0       # ymm0 = factor * B[k][j..j+3]
    vmovupd (%rcx, %rsi, 8), %ymm1    # ymm1 = C[i][j..j+3]
    vaddpd  %ymm0, %ymm1, %ymm1       # ymm1 = C + factor*B
    vmovupd %ymm1, (%rcx, %rsi, 8)
    incq    %rsi
    jmp     .Linner_vec
.Linner_vec_done:

    # Handle remainder j
    movq    %r13, %r14
    andl    $3, %r14d
    leaq    (%rcx, %rsi, 8), %rcx
    leaq    (%rdx, %rsi, 8), %rdx
.Linner_rem:
    testq   %r14, %r14
    jle     .Linner_done
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%rcx), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %r14
    jmp     .Linner_rem
.Linner_done:

    incq    %rax
    jmp     .Lk_loop
.Lk_done:

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
