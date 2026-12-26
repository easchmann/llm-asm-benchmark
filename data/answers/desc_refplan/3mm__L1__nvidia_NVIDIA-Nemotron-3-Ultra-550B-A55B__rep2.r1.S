/* 
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes:
 *   E = A * B       (ni x nj = ni x nk * nk x nj)
 *   F = C * D       (nj x nl = nj x nm * nm x nl)
 *   G = E * F       (ni x nl = ni x nj * nj x nl)
 *
 * All matrices row‑major. E, F, G may be used as scratch; only G is checked.
 */

#include <linux/err.h>

.section .text
.global mm3
.type   mm3, @function
mm3:
    /* ---------- prologue : save callee‑saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15            /* 6 pushes = 48 bytes */

    /* ---------- fetch stack parameters (now at +56 … +96) ---------- */
    /* A=56, B=64, F=72, C=80, D=88, G=96 */

    /* ============================================================
     * Macro for X = Y * Z  (X: p x q, Y: p x r, Z: r x q)
     * Expects on entry:
     *   r13 = X_base, r14 = Y_base, r12 = Z_base
     *   \p_reg = p (rows), \r_reg = r (inner), \q_reg = q (cols)
     * Uses/Clobbers: rbx, rbp, rax, r10, r11, r12, r13, r14, r15, ymm0, ymm1
     * Preserves: \p_reg, \r_reg, \q_reg, all other registers
     * ============================================================ */
    .macro MATMUL p_reg r_reg q_reg
        /* r11 = p */
        movq    \p_reg, %r11
        /* r10 = q & -4 */
        movq    \q_reg, %r10
        andq    $-4, %r10
        /* r12 = Z_base (already), r13 = X_base, r14 = Y_base */
        /* Zero rbx (row index i) */
        xorq    %rbx, %rbx

    10: /* ---- row loop ---- */
        /* Zero row i of X (r13) for q columns */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
    11: /* vector zeroing */
        cmpq    %r10, %rax
        jge     12f
        vmovupd %ymm0, (%r13, %rax, 8)
        addq    $4, %rax
        jmp     11b
    12: /* scalar zeroing tail */
        cmpq    \q_reg, %rax
        jge     13f
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r13, %rax, 8)
        incq    %rax
        jmp     12b
    13:
        /* r15 = current row of Z, start at Z_base (r12) */
        movq    %r12, %r15
        /* Zero rbp (inner index k) */
        xorq    %rbp, %rbp

    20: /* ---- inner loop over k ---- */
        /* Broadcast Y[i][k] from [r14 + 8*rbp] */
        vbroadcastsd (%r14, %rbp, 8), %ymm0

        /* Vector loop over j */
        xorq    %rax, %rax
    21:
        cmpq    %r10, %rax
        jge     22f
        vmovupd (%r15, %rax, 8), %ymm1      /* load Z[k][j:j+3] */
        vmulpd  %ymm0, %ymm1, %ymm1         /* multiply by Y[i][k] */
        vaddpd  (%r13, %rax, 8), %ymm1, %ymm1 /* add X[i][j:j+3] */
        vmovupd %ymm1, (%r13, %rax, 8)      /* store back */
        addq    $4, %rax
        jmp     21b
    22: /* Scalar tail loop */
        cmpq    \q_reg, %rax
        jge     23f
        vmovsd  (%r15, %rax, 8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r13, %rax, 8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13, %rax, 8)
        incq    %rax
        jmp     22b
    23:
        /* Advance k */
        incq    %rbp
        /* Advance r15 to next row of Z: +8*q */
        leaq    (\r_reg, %r15, 8), %r15     /* r15 += 8 * q? Wait: Z is r x q, so row stride is 8*q. But \q_reg is q. We need 8*q. Use lea with \q_reg. */
        /* Correction: leaq (%r15, \q_reg, 8), %r15 */
        leaq    (%r15, \q_reg, 8), %r15
        cmpq    \r_reg, %rbp
        jl      20b

        /* Advance to next row of X: r13 += 8*q */
        leaq    (%r13, \q_reg, 8), %r13
        /* Advance to next row of Y: r14 += 8*r */
        leaq    (%r14, \r_reg, 8), %r14
        /* Advance i */
        incq    %rbx
        cmpq    %r11, %rbx
        jl      10b
    .endm

    /* ============================================================
     * Product 1 : E = A * B   (p=ni, r=nk, q=nj)
     *   X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
     * ============================================================ */
    movq    56(%rsp), %r14      /* Y_base = A */
    movq    64(%rsp), %r12      /* Z_base = B */
    movq    %r9, %r13           /* X_base = E */
    MATMUL  %rdi, %rdx, %rsi    /* p=ni, r=nk, q=nj */

    /* ============================================================
     * Product 2 : F = C * D   (p=nj, r=nm, q=nl)
     *   X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
     * ============================================================ */
    movq    80(%rsp), %r14      /* Y_base = C */
    movq    88(%rsp), %r12      /* Z_base = D */
    movq    72(%rsp), %r13      /* X_base = F */
    MATMUL  %rsi, %r8, %rcx     /* p=nj, r=nm, q=nl */

    /* ============================================================
     * Product 3 : G = E * F   (p=ni, r=nj, q=nl)
     *   X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
     * ============================================================ */
    movq    %r9, %r14           /* Y_base = E */
    movq    72(%rsp), %r12      /* Z_base = F */
    movq    96(%rsp), %r13      /* X_base = G */
    MATMUL  %rdi, %rsi, %rcx    /* p=ni, r=nj, q=nl */

    /* ---------- epilogue ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
