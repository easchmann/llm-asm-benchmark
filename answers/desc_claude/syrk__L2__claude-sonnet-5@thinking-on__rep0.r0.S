/* syrk: C = alpha * A * A^T + beta * C, lower triangle (j <= i) only.
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * SysV ABI argument mapping:
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C
 *   rcx = A
 */

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r12      /* n */
    movq    %rsi, %r13      /* m */
    movq    %rdx, %r14      /* C */
    movq    %rcx, %r15      /* A */
    /* alpha stays in xmm0, beta stays in xmm1; no calls are made so they persist */

    xorq    %rbx, %rbx      /* i = 0 */
.Louter:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* rowA_i = A + i*m*8 */
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rbp   /* rbp = pointer to A row i */

    xorq    %rcx, %rcx      /* j = 0 */
.Linner:
    cmpq    %rbx, %rcx
    jg      .Linner_done    /* stop once j > i */

    /* rowA_j = A + j*m*8 */
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r8    /* r8 = pointer to A row j */

    xorq    %r9, %r9              /* k = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* accumulator */

    movq    %r13, %r10
    andq    $-4, %r10             /* r10 = m rounded down to multiple of 4 */

.Lvec_loop:
    cmpq    %r10, %r9
    jge     .Lvec_done
    vmovupd (%rbp,%r9,8), %ymm3
    vmovupd (%r8,%r9,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %r9
    jmp     .Lvec_loop
.Lvec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2    /* xmm2[0] = full sum of 4 lanes */

.Lscalar_loop:
    cmpq    %r13, %r9
    jge     .Lscalar_done
    vmovsd  (%rbp,%r9,8), %xmm3
    vmovsd  (%r8,%r9,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r9
    jmp     .Lscalar_loop
.Lscalar_done:

    /* xmm2 = dot(A[i,:], A[j,:]) */

    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r11    /* r11 = &C[i*n+j] */

    vmulsd  %xmm0, %xmm2, %xmm2    /* alpha * dot */
    vmovsd  (%r11), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3    /* beta * C[i][j] */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)

    incq    %rcx
    jmp     .Linner
.Linner_done:
    incq    %rbx
    jmp     .Louter

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size syrk, .-syrk
