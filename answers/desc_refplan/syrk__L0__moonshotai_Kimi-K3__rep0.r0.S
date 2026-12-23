/* syrk: void syrk(long n, long m, double alpha, double beta,
 *                   double *C, const double *A)
 *
 * SysV AMD64: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx
 *
 *   for (i = 0; i < n; i++)
 *     for (j = 0; j <= i; j++)
 *       C[i*n+j] = beta*C[i*n+j] + alpha * dot(A+i*m, A+j*m, m)
 *
 * Register use:
 *   rdi = n (kept), rsi = m (kept)
 *   rbx = m & -4            (callee-saved, pushed/popped)
 *   r9  = &C[i][0]          (advances by 8*n per i)
 *   r8  = &A[i][0]          (advances by 8*m per i)
 *   r10 = &A[j][0]          (reset to A each i, advances by 8*m per j)
 *   r11 = j, rdx = i, rax = k
 *   xmm0 = alpha, xmm1 = beta (never clobbered)
 *   ymm2 = dot-product accumulator, ymm3/xmm3 = temp, xmm4 = C element
 */
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m rounded down to multiple of 4

    movq    %rdx, %r9               # r9 = &C[0][0]
    movq    %rcx, %r8               # r8 = &A[0][0]
    xorl    %edx, %edx              # i = 0

.Li_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone                  # while (i < n)

    movq    %rcx, %r10              # r10 = &A[0][0]  (j-th row of A)
    xorl    %r11d, %r11d            # j = 0

.Lj_loop:
    cmpq    %rdx, %r11
    jg      .Lj_end                 # while (j <= i)

    /* d = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              # k = 0

.Lk_vec:                            # vector part: 4 doubles per step
    cmpq    %rbx, %rax
    jge     .Lk_vec_end
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lk_vec
.Lk_vec_end:

    /* horizontal sum of ymm2 into xmm2 (low lane) */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lk_scalar:                         # scalar tail: k in [m&-4, m)
    cmpq    %rsi, %rax
    jge     .Lk_scalar_end
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lk_scalar
.Lk_scalar_end:

    /* C[i][j] = beta * C[i][j] + alpha * d */
    vmovsd  (%r9,%r11,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10     # &A[j][0] += m
    incq    %r11                    # j++
    jmp     .Lj_loop
.Lj_end:

    leaq    (%r9,%rdi,8), %r9       # &C[i][0] += n
    leaq    (%r8,%rsi,8), %r8       # &A[i][0] += m
    incq    %rdx                    # i++
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
