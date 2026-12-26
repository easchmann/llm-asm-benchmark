/*
 * bicg - BiCG kernel implementation using AVX2/FMA
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * System V AMD64 ABI:
 *   RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p,
 *   [RSP+8] = r  (7th argument)
 */

#include <asm/asm.h>

.section .text
.balign 32
.globl bicg
.type bicg, @function

bicg:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved register, load 7th argument
     * ----------------------------------------------------------- */
    push    %r12                    /* save R12 (callee-saved) */
    /* stack: [RSP] = old R12, [RSP+8] = return address, [RSP+16] = r */

    mov     16(%rsp), %r10          /* load r (7th argument) */

    /* -------------------------------------------------------------
     * Compute vector_limit = m & -4  (largest multiple of 4 <= m)
     * Store in R12 (callee-saved, preserved across outer loop)
     * ----------------------------------------------------------- */
    mov     %rdi, %r12              /* R12 = m */
    and     $-4, %r12               /* R12 = m & ~3 */

    /* -------------------------------------------------------------
     * Zero the output array s[0..m-1]
     * ----------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* YMM0 = 0.0 (4 doubles) */
    xor     %rax, %rax              /* j = 0 */

.Lzero_vec:
    cmp     %r12, %rax
    jae     .Lzero_rem
    vmovupd %ymm0, (%rcx,%rax,8)    /* store 4 zeros to s[j] */
    add     $4, %rax
    jmp     .Lzero_vec

.Lzero_rem:
    cmp     %rdi, %rax
    jae     .Lzero_done
    vxorpd  %xmm0, %xmm0, %xmm0     /* XMM0 = 0.0 (scalar) */
    vmovsd  %xmm0, (%rcx,%rax,8)    /* store one zero to s[j] */
    inc     %rax
    jmp     .Lzero_rem

.Lzero_done:
    /* -------------------------------------------------------------
     * Outer loop: for each row i = 0 .. n-1
     * R11 = i (row index)
     * RDX = current row of A (advances by m*8 each iteration)
     * R10 = current element of r (advances by 8 each iteration)
     * ----------------------------------------------------------- */
    xor     %r11, %r11              /* i = 0 */

.Louter:
    cmp     %rsi, %r11
    jae     .Louter_done            /* if i >= n, exit */

    /* Load r[i] and broadcast to YMM4 (4 copies) */
    vmovsd  (%r10), %xmm4           /* load r[i] (scalar) */
    vbroadcastsd %xmm4, %ymm4       /* YMM4 = {r[i], r[i], r[i], r[i]} */

    /* Zero vector accumulator for q[i] */
    vxorpd  %ymm0, %ymm0, %ymm0     /* YMM0 = 0.0 */

    /* -----------------------------------------------------------
     * Inner vector loop: j = 0, 4, 8, ... < vector_limit
     * --------------------------------------------------------- */
    xor     %rax, %rax              /* j = 0 */

.Linner_vec:
    cmp     %r12, %rax
    jae     .Linner_vec_done        /* if j >= vector_limit, done */

    vmovupd (%rdx,%rax,8), %ymm1    /* load A[i][j..j+3] */
    vmovupd (%r9,%rax,8), %ymm2     /* load p[j..j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0 /* q_acc += A * p */

    vmovupd (%rcx,%rax,8), %ymm6    /* load s[j..j+3] */
    vfmadd231pd %ymm1, %ymm4, %ymm6 /* s += A * r[i] */
    vmovupd %ymm6, (%rcx,%rax,8)    /* store updated s */

    add     $4, %rax
    jmp     .Linner_vec

.Linner_vec_done:
    /* -----------------------------------------------------------
     * Horizontal reduction of YMM0 -> XMM0 (scalar q accumulator)
     * YMM0 has 4 partial sums; sum them into XMM0[0]
     * --------------------------------------------------------- */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits -> XMM1 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add low + high */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add: XMM0[0] = sum of 4 lanes */

    /* -----------------------------------------------------------
     * Inner remainder loop: j = vector_limit .. m-1 (scalar)
     * --------------------------------------------------------- */
.Linner_rem:
    cmp     %rdi, %rax
    jae     .Linner_rem_done        /* if j >= m, done */

    vmovsd  (%rdx,%rax,8), %xmm1    /* load A[i][j] */
    vmovsd  (%r9,%rax,8), %xmm2     /* load p[j] */
    vmulsd  %xmm1, %xmm2, %xmm3     /* A * p */
    vaddsd  %xmm3, %xmm0, %xmm0     /* q_acc += A*p */

    vmovsd  (%rcx,%rax,8), %xmm3    /* load s[j] */
    vmulsd  %xmm1, %xmm4, %xmm1     /* A * r[i] (xmm4 holds scalar r[i]) */
    vaddsd  %xmm1, %xmm3, %xmm3     /* s[j] += A*r[i] */
    vmovsd  %xmm3, (%rcx,%rax,8)    /* store s[j] */

    inc     %rax
    jmp     .Linner_rem

.Linner_rem_done:
    /* Store q[i] */
    vmovsd  %xmm0, (%r8,%r11,8)

    /* Advance to next row */
    lea     (%rdx,%rdi,8), %rdx     /* RDX += m*8 (next row of A) */
    add     $8, %r10                /* R10 += 8 (next r element) */
    inc     %r11                    /* i++ */
    jmp     .Louter

.Louter_done:
    /* -------------------------------------------------------------
     * Epilogue
     * ----------------------------------------------------------- */
    pop     %r12                    /* restore R12 */
    vzeroupper                      /* avoid AVX-SSE transition penalty */
    ret

.size bicg, .-bicg
