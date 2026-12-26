/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V calling convention:
 *   n     -> %rdi
 *   m     -> %rsi
 *   alpha -> %xmm0
 *   beta  -> %xmm1
 *   C     -> %rdx
 *   A     -> %rcx
 *
 * Updates only the lower triangle (including diagonal) of C:
 *   C[i][j] = beta*C[i][j] + alpha * dot(row i of A, row j of A),  j <= i
 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha (low lane also alpha)
    vbroadcastsd %xmm1, %ymm1        # ymm1 = beta  (low lane also beta)

    xorq    %r8, %r8                 # i = 0
.Li_loop:
    cmpq    %rdi, %r8
    jge     .Li_done                 # while (i < n)

    movq    %r8, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10      # r10 = &A[i*m]   (row i of A)

    movq    %r8, %r11
    imulq   %rdi, %r11
    leaq    (%rdx,%r11,8), %r11      # r11 = &C[i*n]   (row i of C)

    xorq    %r9, %r9                 # j = 0
.Lj_loop:
    cmpq    %r8, %r9
    jg      .Lj_done                 # while (j <= i)

    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %rax      # rax = &A[j*m]   (row j of A)

    /* ---- dot product of A row i and A row j, length m ---- */
    vxorpd  %ymm2, %ymm2, %ymm2      # vector accumulator 0
    vxorpd  %ymm3, %ymm3, %ymm3      # vector accumulator 1

    movq    %rsi, %r12
    andq    $-8, %r12                # m rounded down to a multiple of 8
    movq    %rsi, %r13
    andq    $-4, %r13                # m rounded down to a multiple of 4
    xorq    %rbx, %rbx               # k = 0

    /* 8 elements per iteration, two independent FMA chains */
.Lk8_loop:
    cmpq    %r12, %rbx
    jge     .Lk8_done
    vmovupd (%r10,%rbx,8), %ymm4
    vmovupd (%rax,%rbx,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd 32(%r10,%rbx,8), %ymm4
    vmovupd 32(%rax,%rbx,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3
    addq    $8, %rbx
    jmp     .Lk8_loop
.Lk8_done:

    /* 4 elements per iteration */
.Lk4_loop:
    cmpq    %r13, %rbx
    jge     .Lk4_done
    vmovupd (%r10,%rbx,8), %ymm4
    vmovupd (%rax,%rbx,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    addq    $4, %rbx
    jmp     .Lk4_loop
.Lk4_done:

    vaddpd  %ymm3, %ymm2, %ymm2      # merge accumulators

    /* horizontal sum of 4 lanes of ymm2 into low lane of xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* scalar remainder */
.Lk1_loop:
    cmpq    %rsi, %rbx
    jge     .Lk1_done
    vmovsd  (%r10,%rbx,8), %xmm4
    vfmadd231sd (%rax,%rbx,8), %xmm4, %xmm2   # s += A[i][k]*A[j][k]
    addq    $1, %rbx
    jmp     .Lk1_loop
.Lk1_done:

    /* C[i][j] = beta*C[i][j] + alpha*s */
    vmovsd  (%r11,%r9,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4            # beta * C[i][j]
    vfmadd231sd %xmm2, %xmm0, %xmm4        # + alpha * s
    vmovsd  %xmm4, (%r11,%r9,8)

    addq    $1, %r9                  # j++
    jmp     .Lj_loop
.Lj_done:

    addq    $1, %r8                  # i++
    jmp     .Li_loop
.Li_done:

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
