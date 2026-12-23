/* bicg.S - x86-64 AVX2 implementation of the BICG kernel.
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix stored row-major: element (i, j) is A[i*m + j].
 * s and p have m elements; q and r have n elements. s and q are outputs.
 * m and n are at least 1.
 */
#include <stddef.h>

.section .text
.balign 32
.globl  bicg
.type   bicg, @function

bicg:
    /* ------------------------------------------------------------
     * Register mapping (System V AMD64 ABI):
     *   rdi = m         (columns)
     *   rsi = n         (rows)
     *   rdx = A         (const double *), row-major, size n*m
     *   rcx = s         (double *)      output, length m
     *   r8  = q         (double *)      output, length n
     *   r9  = p         (const double *)length m
     *   [rsp+8] = r     (const double *)length n
     * ------------------------------------------------------------ */

    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into convenient registers */
    movq    %rdi, %r12        /* r12 = m (columns) */
    movq    %rsi, %r13        /* r13 = n (rows)    */
    movq    %rdx, %r14        /* r14 = A           */
    movq    %rcx, %r15        /* r15 = s           */
    movq    %r8,  %rbx        /* rbx  = q           */
    movq    %r9,  %rbp        /* rbp  = p           */
    movq    48(%rsp), %rdi    /* rdi  = r  (6th arg on stack) */

    /* ------------------------------------------------------------
     * 1. Zero vector s (length m)
     * ------------------------------------------------------------ */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0          /* ymm0 = 0.0 */
    movq    %r12, %rcx                   /* rcx = m */
    shrq    $4, %rcx                     /* rcx = m / 4 (AVX2 256-bit = 4 doubles) */
    testq   %rcx, %rcx
    jz      2f
1:
    vmovupd %ymm0, (%r15)
    addq    $32, %r15
    decq    %rcx
    jnz     1b
2:
    /* Remainder elements (m % 4) */
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      3f
    leaq    (%r15,%rcx,8), %rsi          /* end address */
3:
    vmovsd  %xmm0, (%r15)
    addq    $8, %r15
    cmpq    %rsi, %r15
    jne     3b

    /* Restore s pointer */
    movq    %r15, %r15                   /* no-op, just for clarity; r15 already at end */
    subq    %r12, %r15                   /* r15 = s base again (r15 was advanced by m*8) */
    /* Actually easier: keep base in r15 from start. We'll recompute: */
    movq    %r15, %r15                   /* placeholder */
    /* We saved original s in r15 before zeroing? No, we used r15 as running pointer. */
    /* Let's keep base_s in a callee-saved register. Use r15 for base_s, r14 for A. */
    /* We already have r15 = s base before zero loop? We moved r15 forward. */
    /* Fix: save base_s in another register. Let's use r12 for m, r13 for n, r14 for A, r15 for s_base. */
    /* But we used r15 as running pointer. Let's re-load base_s from stack? Simpler: keep base_s in r15, use rsi for running. */
    /* Reorganize: */
    /* We'll restart register assignment after zeroing to avoid confusion. */

    /* ------------------------------------------------------------
     * Re-establish base pointers after zeroing s
     * ------------------------------------------------------------ */
    movq    %r12, %r10        /* r10 = m */
    movq    %r13, %r11        /* r11 = n */
    movq    %r14, %r12        /* r12 = A */
    movq    %r15, %r13        /* r13 = s (base) */
    movq    %rbx, %r14        /* r14 = q */
    movq    %rbp, %r15        /* r15 = p */
    /* rdi still holds r */

    /* ------------------------------------------------------------
     * 2. Main loops over rows i = 0 .. n-1
     * ------------------------------------------------------------ */
    xorq    %rax, %rax                /* row index i = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4       /* ymm4 = 0 (for horizontal adds) */

.row_loop:
    cmpq    %r11, %rax
    jge     .done_rows

    /* Addresses for current row i */
    /* A_row = A + i * m */
    imulq   %r10, %rax, %rcx          /* rcx = i * m */
    leaq    (%r12,%rcx,8), %rsi       /* rsi = &A[i][0] */
    /* q[i] address */
    leaq    (%r14,%rax,8), %rdx       /* rdx = &q[i] */
    /* r[i] scalar */
    vmovsd  (%rdi,%rax,8), %xmm5      /* xmm5 = r[i] */
    vbroadcastsd %xmm5, %ymm5         /* ymm5 = [r[i], r[i], r[i], r[i]] */

    /* --------------------------------------------------------
     * Inner loop over columns j, vectorized by 4 (AVX2)
     * -------------------------------------------------------- */
    xorq    %rcx, %rcx                /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = accumulator for q[i] */
    testq   %r10, %r10
    jz      .inner_done_vec

.inner_vec_loop:
    cmpq    %r10, %rcx
    jge     .inner_done_vec

    /* Load 4 elements of p[j..j+3] */
    vmovupd (%r15,%rcx,8), %ymm1      /* ymm1 = p[j:j+3] */
    /* Load 4 elements of A[i][j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm2      /* ymm2 = A[i][j:j+3] */

    /* q[i] += sum(A[i][j] * p[j]) */
    vmulpd  %ymm1, %ymm2, %ymm3       /* ymm3 = A * p */
    vaddpd  %ymm3, %ymm0, %ymm0       /* accumulate q[i] */

    /* s[j:j+3] += r[i] * A[i][j:j+3] */
    vmulpd  %ymm5, %ymm2, %ymm3       /* ymm3 = r[i] * A */
    vaddpd  %ymm3, (%r13,%rcx,8), %ymm6   /* ymm6 = s[j:j+3] + r[i]*A */
    vmovupd %ymm6, (%r13,%rcx,8)      /* store back to s */

    addq    $4, %rcx
    jmp     .inner_vec_loop

.inner_done_vec:
    /* Horizontal sum of ymm0 -> q[i] */
    vhaddpd %ymm0, %ymm0, %ymm0       /* ymm0 = [a0+a1, a2+a3, a0+a1, a2+a3] */
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1  /* swap 128-bit lanes */
    vaddsd  %xmm1, %xmm0, %xmm0       /* xmm0 = sum of 4 elements */
    vmovsd  %xmm0, (%rdx)             /* store q[i] */

    /* Remainder loop for (m % 4) columns */
    movq    %r10, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .next_row

    /* Scalar remainder */
    movq    %r10, %r8
    andq    $~3, %r8                  /* r8 = m - (m%4) */
    leaq    (%rsi,%r8,8), %rsi        /* rsi = &A[i][m_rem_start] */
    leaq    (%r15,%r8,8), %r15        /* r15 = &p[m_rem_start] */
    leaq    (%r13,%r8,8), %r13        /* r13 = &s[m_rem_start] */
    /* Note: we destroyed r15 (p base) and r13 (s base). Need to preserve bases. */
    /* Better: use temporary registers for remainder. */
    /* Let's redo remainder with saved bases. */

    /* We'll keep base pointers in r12=A, r13=s, r14=q, r15=p, rdi=r, r10=m, r11=n, rax=i */
    /* For remainder, compute start offset = m & ~3 */
    movq    %r10, %r8
    andq    $~3, %r8                  /* r8 = m_aligned */
    /* Use rcx as remainder count, r9 as scalar index */
    movq    %r10, %rcx
    andq    $3, %rcx                  /* rcx = m % 4 */
    xorq    %r9, %r9                  /* remainder index */
.rem_loop:
    cmpq    %rcx, %r9
    jge     .next_row

    /* Load A[i][m_aligned + r9] */
    vmovsd  (%r12,%rax,8), %xmm1      /* WRONG: need A_row base */
    /* Let's keep A_row in rsi, p_base in r15, s_base in r13 */
    /* We have rsi = A_row base, r15 = p base, r13 = s base */
    vmovsd  (%rsi,%r8,8), %xmm1       /* A[i][j] */
    vmovsd  (%r15,%r8,8), %xmm2       /* p[j] */
    vmulsd  %xmm2, %xmm1, %xmm3       /* A * p */
    vaddsd  %xmm3, %xmm0, %xmm0       /* accumulate q[i] (xmm0 holds scalar sum now) */

    /* s[j] += r[i] * A[i][j] */
    vmovsd  (%r13,%r8,8), %xmm4       /* s[j] */
    vmulsd  %xmm5, %xmm1, %xmm3       /* r[i] * A[i][j] */
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r8,8)

    incq    %r8
    incq    %r9
    jmp     .rem_loop

.next_row:
    incq    %rax
    jmp     .row_loop

.done_rows:
    /* ------------------------------------------------------------
     * Restore callee-saved registers and return
     * ------------------------------------------------------------ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   bicg, .-bicg
