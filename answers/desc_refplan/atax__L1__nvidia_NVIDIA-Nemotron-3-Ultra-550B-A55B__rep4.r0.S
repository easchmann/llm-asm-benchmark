/* atax.S - AVX implementation of atax kernel */
#include <asm/asm.h>

.text
.balign 32
.globl atax
.type atax, @function

atax:
    /* ------------------------------------------------------------
     * Arguments (System V AMD64 ABI):
     *   rdi = m (rows)
     *   rsi = n (columns)
     *   rdx = A (matrix, row-major, m x n)
     *   rcx = x (vector, length n)
     *   r8  = y (output vector, length n)
     *   r9  = tmp (scratch vector, length m)
     * ------------------------------------------------------------ */

    /* r11 = n rounded down to multiple of 4 */
    mov     %rsi, %r11
    and     $-4, %r11                /* r11 = n & -4 */

    /* ------------------------------------------------------------
     * Clear y[0..n-1] to 0.0
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0      /* ymm0 = 0.0 (four doubles) */
    xor     %r10, %r10               /* j = 0 */
.L_clear_y_vec:
    cmp     %r11, %r10
    jae     .L_clear_y_sca
    vmovupd %ymm0, (%r8,%r10,8)      /* store 4 zeros */
    add     $4, %r10
    jmp     .L_clear_y_vec
.L_clear_y_sca:
    cmp     %rsi, %r10
    jae     .L_clear_y_done
    vmovq   %xmm0, (%r8,%r10,8)      /* store 1 zero (low 64 bits of ymm0) */
    inc     %r10
    jmp     .L_clear_y_sca
.L_clear_y_done:

    /* ------------------------------------------------------------
     * Row loop: for i = 0 .. m-1
     * rdx  = pointer to current row of A
     * r9   = pointer to tmp[i]
     * rdi  = remaining rows counter (starts at m)
     * ------------------------------------------------------------ */
.L_row_loop:
    test    %rdi, %rdi
    je      .L_row_done

    /* ---- Dot product: s = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm1, %ymm1, %ymm1      /* accumulator = 0 */
    xor     %r10, %r10               /* j = 0 */
.L_dot_vec:
    cmp     %r11, %r10
    jae     .L_dot_sca
    vmovupd (%rdx,%r10,8), %ymm3     /* load 4 elements of A row */
    vmovupd (%rcx,%r10,8), %ymm4     /* load 4 elements of x */
    vmulpd  %ymm4, %ymm3, %ymm3      /* multiply */
    vaddpd  %ymm3, %ymm1, %ymm1      /* accumulate */
    add     $4, %r10
    jmp     .L_dot_vec
.L_dot_sca:
    cmp     %rsi, %r10
    jae     .L_dot_hsum
    vmovsd  (%rdx,%r10,8), %xmm3     /* load one A element */
    vmovsd  (%rcx,%r10,8), %xmm4     /* load one x element */
    vmulsd  %xmm4, %xmm3, %xmm3      /* multiply */
    vaddsd  %xmm3, %xmm1, %xmm1      /* accumulate into low lane of ymm1 */
    inc     %r10
    jmp     .L_dot_sca

.L_dot_hsum:
    /* Horizontal sum of ymm1 (4 lanes) -> xmm0 */
    vextractf128 $1, %ymm1, %xmm2    /* high 128 bits */
    vaddpd  %xmm2, %xmm1, %xmm1      /* add high to low */
    vpermilpd $1, %xmm1, %xmm2       /* swap the two doubles in low 128 */
    vaddsd  %xmm2, %xmm1, %xmm0      /* final scalar sum in xmm0 */

    /* Store tmp[i] = s */
    vmovsd  %xmm0, (%r9)

    /* ---- Update y: y[j] += A[i][j] * s ---- */
    /* Broadcast s to all four lanes of ymm2 */
    vbroadcastsd (%r9), %ymm2        /* load tmp[i] and broadcast */
    xor     %r10, %r10               /* j = 0 */
.L_upd_y_vec:
    cmp     %r11, %r10
    jae     .L_upd_y_sca
    vmovupd (%rdx,%r10,8), %ymm3     /* load 4 A elements */
    vmulpd  %ymm2, %ymm3, %ymm3      /* multiply by s */
    vmovupd (%r8,%r10,8), %ymm4      /* load 4 y elements */
    vaddpd  %ymm3, %ymm4, %ymm4      /* add */
    vmovupd %ymm4, (%r8,%r10,8)      /* store back */
    add     $4, %r10
    jmp     .L_upd_y_vec
.L_upd_y_sca:
    cmp     %rsi, %r10
    jae     .L_upd_y_done
    vmovsd  (%rdx,%r10,8), %xmm3     /* load one A element */
    vmulsd  %xmm0, %xmm3, %xmm3      /* multiply by s (xmm0) */
    vaddsd  (%r8,%r10,8), %xmm3, %xmm3 /* add y[j] */
    vmovsd  %xmm3, (%r8,%r10,8)      /* store back */
    inc     %r10
    jmp     .L_upd_y_sca
.L_upd_y_done:

    /* Advance to next row */
    lea     (%rdx,%rsi,8), %rdx      /* rdx += n * 8 (next row) */
    add     $8, %r9                  /* r9 += 8 (next tmp) */
    dec     %rdi
    jne     .L_row_loop

.L_row_done:
    vzeroupper
    ret

.size atax, .-atax
