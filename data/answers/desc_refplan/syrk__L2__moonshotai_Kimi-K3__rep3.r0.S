    .text
    .globl  syrk
    .type   syrk, @function

/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C = alpha * A * A^T + beta * C, lower triangle only (j <= i).
 *
 * Register use:
 *   rbx = m & -4 (vector loop bound, callee-saved)
 *   r9  = pointer to current row of C (advances by 8*n)
 *   r8  = pointer to row i of A (advances by 8*m)
 *   r10 = pointer to row j of A (reset to A each outer iteration)
 *   rdx = i, r11 = j, rax = k
 *   ymm2 = dot-product accumulator, ymm3 = scratch
 *   xmm0 = alpha, xmm1 = beta (never clobbered)
 */
syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m rounded down to multiple of 4

    movq    %rdx, %r9               # r9 = &C[0][0]
    movq    %rcx, %r8               # r8 = &A[0][0] (row i)
    xorl    %edx, %edx              # i = 0

.Lrow:
    movq    %rcx, %r10              # r10 = &A[0][0] (row j)
    xorl    %r11d, %r11d            # j = 0

.Lcol:
    /* d = dot(row i of A, row j of A, length m) */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              # k = 0

.Lkvec:
    cmpq    %rbx, %rax
    jge     .Lkvec_done
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lkvec
.Lkvec_done:

    /* horizontal sum of the 4 lanes into xmm2 (low double) */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lktail:                            # scalar tail while k < m
    cmpq    %rsi, %rax
    jge     .Lktail_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lktail
.Lktail_done:

    /* C[i][j] = alpha * d + beta * C[i][j] */
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10     # next row j of A
    incq    %r11
    cmpq    %rdx, %r11              # j <= i ?
    jle     .Lcol

    leaq    (%r9,%rdi,8), %r9       # next row of C
    leaq    (%r8,%rsi,8), %r8       # next row i of A
    incq    %rdx
    cmpq    %rdi, %rdx              # i < n ?
    jl      .Lrow

    popq    %rbx
    vzeroupper
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
