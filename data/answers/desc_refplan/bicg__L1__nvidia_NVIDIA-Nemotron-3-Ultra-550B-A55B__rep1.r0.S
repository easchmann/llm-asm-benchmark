/*
 * BICG kernel: Bi-Conjugate Gradient
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m (row-major). s and p have length m; q and r have length n.
 * s and q are outputs; s is zeroed first.
 *
 * Uses AVX (256-bit) with separate multiply/add.
 * No AVX-512. System V AMD64 ABI.
 */

#include <sys/asm.h>

.section .text
.align 16
.globl bicg
.type  bicg, @function

bicg:
    /* Arguments:
     *   rdi = m
     *   rsi = n
     *   rdx = A
     *   rcx = s
     *   r8  = q
     *   r9  = p
     *   8(%rsp) = r
     */

    /* Load r (7th argument) into r10 */
    movq    8(%rsp), %r10

    /* r11 = m & -4 (vector loop limit) */
    movq    %rdi, %r11
    andq    $-4, %r11

    /* Zero ymm0 for clearing s */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* ---- Clear s[0..m-1] ---- */
    xorq    %rax, %rax                /* j = 0 */
clear_vec:
    cmpq    %r11, %rax
    jge     clear_scl
    vmovupd %ymm0, (%rcx,%rax,8)      /* store 4 zeros */
    addq    $4, %rax
    jmp     clear_vec
clear_scl:
    cmpq    %rdi, %rax                /* m in rdi */
    jge     clear_done
    vmovsd  %xmm0, (%rcx,%rax,8)      /* scalar zero */
    incq    %rax
    jmp     clear_scl
clear_done:

    /* ---- Outer loop over rows (n iterations) ---- */
    /* rsi = n (row counter), rdx = current row of A, r10 = current r, r8 = current q */
row_loop:
    /* Zero dot-product accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Broadcast r[i] into ymm3 */
    vbroadcastsd (%r10), %ymm3        /* ymm3 = {r[i], r[i], r[i], r[i]} */

    /* Vector part of column loop */
    xorq    %rax, %rax                /* j = 0 */
vec_col_loop:
    cmpq    %r11, %rax
    jge     vec_col_done

    /* Load A[i][j..j+3] and p[j..j+3] */
    vmovupd (%rdx,%rax,8), %ymm4      /* ymm4 = A row segment */
    vmovupd (%r9,%rax,8), %ymm5       /* ymm5 = p segment */

    /* ymm5 = A * p; accumulate into ymm2 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* ymm4 = A * r[i]; update s */
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%rcx,%rax,8), %ymm5      /* load s segment */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)      /* store updated s */

    addq    $4, %rax
    jmp     vec_col_loop
vec_col_done:

    /* Reduce ymm2 (4 doubles) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm1     /* high 128 bits */
    vaddpd  %xmm1, %xmm2, %xmm2       /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2       /* horizontal add: xmm2[0] = sum of all 4 */

    /* Scalar tail of column loop */
    /* xmm3 already holds r[i] (low 64 bits of ymm3) */
scl_col_loop:
    cmpq    %rdi, %rax                /* m in rdi */
    jge     scl_col_done

    vmovsd  (%rdx,%rax,8), %xmm4      /* A[i][j] */
    vmovsd  (%r9,%rax,8), %xmm5       /* p[j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2       /* dot product */

    vmulsd  %xmm3, %xmm4, %xmm4       /* A[i][j] * r[i] */
    vmovsd  (%rcx,%rax,8), %xmm5      /* s[j] */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)      /* s[j] += ... */

    incq    %rax
    jmp     scl_col_loop
scl_col_done:

    /* Store q[i] */
    vmovsd  %xmm2, (%r8)

    /* Advance to next row */
    leaq    (%rdx,%rdi,8), %rdx       /* rdx += m*8 (next row) */
    addq    $8, %r10                  /* r += 1 */
    addq    $8, %r8                   /* q += 1 */
    decq    %rsi                      /* n-- */
    jnz     row_loop

    /* Clean up upper ymm state */
    vzeroupper
    ret

.size bicg, .-bicg
