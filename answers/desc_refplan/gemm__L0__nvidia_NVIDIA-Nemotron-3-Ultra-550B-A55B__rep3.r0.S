/* gemm.S - matrix multiplication C = beta*C + alpha*A*B using AVX
 *
 * A: ni x nk, B: nk x nj, C: ni x nj (all row-major)
 * ni, nj, nk >= 1
 */

#include <linux/unistd.h>

.text
.globl gemm
.type gemm, @function
gemm:
    /* System V ABI:
     * rdi = ni, rsi = nj, rdx = nk
     * rcx = C, r8 = A, r9 = B
     * xmm0 = alpha, xmm1 = beta
     */

    push    %rbx                    /* save callee-saved rbx */
    vbroadcastsd %xmm1, %ymm5       /* ymm5 = [beta, beta, beta, beta] */

    /* rbx = nj rounded down to multiple of 4 (end of vector part) */
    mov     %rsi, %rbx              /* rbx = nj */
    and     $-4, %rbx               /* rbx = nj & -4 */

    /* Outer loop over rows i = 0 .. ni-1 */
    test    %rdi, %rdi
    jz      .Ldone                  /* ni == 0 (not possible per spec, but safe) */

.Lrow_loop:
    /* ---- Scale current row of C by beta ---- */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    xor     %rax, %rax              /* j = 0 */
    test    %rbx, %rbx
    jz      .Lscale_scalar

.Lscale_vec:
    vmovupd (%rcx,%rax,8), %ymm3    /* load C[i][j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm3     /* multiply by beta */
    vmovupd %ymm3, (%rcx,%rax,8)    /* store back */
    add     $4, %rax                /* j += 4 */
    cmp     %rbx, %rax
    jl      .Lscale_vec

    /* Scalar part: j = rbx .. nj-1 */
.Lscale_scalar:
    cmp     %rsi, %rax
    jge     .Lscale_done

.Lscale_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     /* xmm1 = beta */
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lscale_scalar_loop

.Lscale_done:
    /* ---- Loop over k = 0 .. nk-1 ---- */
    xor     %r11, %r11              /* k = 0 */
    mov     %r9, %r10               /* r10 = pointer to row k of B (starts at B) */
    test    %rdx, %rdx
    jz      .Lk_done                /* nk == 0 (not possible per spec) */

.Lk_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2     /* load A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2     /* multiply by alpha (xmm0) */
    vbroadcastsd %xmm2, %ymm2       /* broadcast to ymm2 */

    /* Update C row: C[i][j] += s * B[k][j] */
    /* Vector part */
    xor     %rax, %rax              /* j = 0 */
    test    %rbx, %rbx
    jz      .Lk_scalar

.Lk_vec:
    vmovupd (%rcx,%rax,8), %ymm3    /* load C[i][j..j+3] */
    vmovupd (%r10,%rax,8), %ymm4    /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4     /* ymm4 = s * B[k][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3     /* C += s*B */
    vmovupd %ymm3, (%rcx,%rax,8)    /* store */
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lk_vec

    /* Scalar part */
.Lk_scalar:
    cmp     %rsi, %rax
    jge     .Lk_scalar_done

.Lk_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4     /* xmm2 holds scalar s in low lane */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lk_scalar_loop

.Lk_scalar_done:
    /* Advance to next row of B: r10 += 8 * nj */
    lea     (%r10,%rsi,8), %r10
    inc     %r11
    cmp     %rdx, %r11
    jl      .Lk_loop

.Lk_done:
    /* Advance to next row of C and A */
    lea     (%rcx,%rsi,8), %rcx     /* C += 8 * nj */
    lea     (%r8,%rdx,8), %r8       /* A += 8 * nk */
    dec     %rdi
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %rbx
    ret

.size gemm, .-gemm
