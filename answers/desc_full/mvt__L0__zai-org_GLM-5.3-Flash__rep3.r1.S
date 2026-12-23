/* mvt.S — GNU assembler, AT&T syntax, x86-64 System V
 *
 * void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]   (dot product of row i of A with y_1)
 * Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]   (per j: x2[:] += y_2[j] * A_row_j,
 *                                             writes go to fixed x2 base + i*8)
 *
 * AVX (256-bit) inner loops, scalar AVX ops for remainders.
 * No AVX-512, no calls, no FMA.
 */

    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    movq    %rdi, %r13              /* r13 = n                        */
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r12              /* r12 = n*8 (row stride, bytes)  */

/* ------------------------------------------------------------------
 * Part 1: for each i: x1[i] += dot(A_row_i, y_1)
 * r10 = current row of A, r11 = current element of x1, r14 = i
 * ------------------------------------------------------------------ */
    movq    %r9,  %r10              /* r10 = &A[0][0]                 */
    movq    %rsi, %r11              /* r11 = &x1[0]                   */
    xorl    %r14d, %r14d

.L1_row:
    cmpq    %r13, %r14
    jae     .L1_done
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator (all lanes zero)   */
    xorl    %ebx, %ebx              /* rbx = byte offset j*8          */
    movq    %r12, %rax
    andq    $-32, %rax              /* rax = floor(n/4)*32 (vec part) */

.L1_vec:
    cmpq    %rax, %rbx
    jae     .L1_tail
    vmovupd (%r10,%rbx), %ymm2
    vmulpd  (%rcx,%rbx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rbx
    jmp     .L1_vec

.L1_tail:                           /* remaining 0..3 doubles         */
    cmpq    %r12, %rbx
    jae     .L1_red
    vmovsd  (%r10,%rbx), %xmm2
    vmulsd  (%rcx,%rbx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rbx
    jmp     .L1_tail

.L1_red:                            /* horizontal sum of 4 lanes      */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       /* [s0+s2, s1+s3]                */
    vhaddpd %xmm0, %xmm0, %xmm0       /* full sum in both lanes        */
    vaddsd  (%r11), %xmm0, %xmm0      /* x1[i] += sum                  */
    vmovsd  %xmm0, (%r11)
    addq    $8, %r11
    addq    %r12, %r10
    addq    $1, %r14
    jmp     .L1_row

.L1_done:

/* ------------------------------------------------------------------
 * Part 2: for each j: broadcast y_2[j], then
 *         x2[i] += y_2[j] * A[j*n+i] for all i  (contiguous in i)
 * r10 = current row of A, r11 = fixed x2 base, r14 = j
 * NOTE: r11 stays at &x2[0]; the inner offset indexes i, so writes
 *       always land inside x2[0..n-1].
 * ------------------------------------------------------------------ */
    xorl    %r14d, %r14d
    movq    %r9,  %r10              /* r10 = &A[0][0]                 */
    movq    %rdx, %r11              /* r11 = &x2[0] (fixed)           */

.L2_col:
    cmpq    %r13, %r14
    jae     .L2_done
    vbroadcastsd (%r8,%r14,8), %ymm0 /* ymm0 = y_2[j]                 */
    xorl    %ebx, %ebx              /* rbx = byte offset i*8          */
    movq    %r12, %rax
    andq    $-32, %rax              /* rax = floor(n/4)*32 (vec part) */

.L2_vec:
    cmpq    %rax, %rbx
    jae     .L2_tail
    vmulpd  (%r10,%rbx), %ymm0, %ymm2
    vaddpd  (%r11,%rbx), %ymm2, %ymm1
    vmovupd %ymm1, (%r11,%rbx)
    addq    $32, %rbx
    jmp     .L2_vec

.L2_tail:                           /* remaining 0..3 doubles         */
    cmpq    %r12, %rbx
    jae     .L2_next
    vmulsd  (%r10,%rbx), %xmm0, %xmm2
    vaddsd  (%r11,%rbx), %xmm2, %xmm1
    vmovsd  %xmm1, (%r11,%rbx)
    addq    $8, %rbx
    jmp     .L2_tail

.L2_next:
    addq    $1, %r14
    addq    %r12, %r10              /* next row of A                  */
    jmp     .L2_col

.L2_done:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
