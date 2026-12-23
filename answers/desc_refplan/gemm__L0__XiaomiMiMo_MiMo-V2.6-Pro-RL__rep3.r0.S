/* gemm:  C[i][j] = beta * C[i][j] + sum_k alpha * A[i][k] * B[k][j]
 *
 * Arguments (System V AMD64):
 *   rdi = ni, rsi = nj, rdx = nk
 *   rcx = C  (ni x nj, row-major)
 *   r8  = A  (ni x nk, row-major)
 *   r9  = B  (nk x nj, row-major)
 *   xmm0 = alpha, xmm1 = beta
 *
 * Registers used:
 *   rdi : rows of C still to do
 *   rcx : current row of C      (advances by 8*nj)
 *   r8  : current row of A      (advances by 8*nk)
 *   r9  : base of B
 *   r10 : current row of B      (base + 8*nj*k, reset per row of C)
 *   r11 : k
 *   rax : column index j
 *   rbx : nj & -4  (end of the vector part), caller-saved: pushed/popped
 *   rsi : nj, rdx : nk (unchanged, used as strides)
 *   ymm5 : beta broadcast; ymm2 : alpha*A[i][k] broadcast
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx

        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = end of vector part (nj & ~3) */

        vbroadcastsd %xmm1, %ymm5       /* ymm5 = beta in all four lanes */

.Lrow:                                  /* rdi rows remaining */
        /* ---- C[i][*] *= beta ---- */
        xorq    %rax, %rax
.Lbeta_vec:
        cmpq    %rbx, %rax
        jge     .Lbeta_sca
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lbeta_vec

.Lbeta_sca:
        cmpq    %rsi, %rax
        jge     .Lbeta_end
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lbeta_sca

.Lbeta_end:
        /* ---- accumulate alpha * A[i][k] * B[k][*] over k ---- */
        movq    %r9, %r10               /* r10 = row 0 of B */
        xorq    %r11, %r11              /* r11 = k */

.Lk:
        cmpq    %rdx, %r11
        jge     .Lk_end

        vmulsd  (%r8,%r11,8), %xmm0, %xmm2   /* s = alpha * A[i][k] */
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax
.Lvec:
        cmpq    %rbx, %rax
        jge     .Lvec_end
        vmovupd (%r10,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd (%rcx,%rax,8), %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lvec

.Lvec_end:
.Lsca:
        cmpq    %rsi, %rax
        jge     .Lsca_end
        vmulsd  (%r10,%rax,8), %xmm2, %xmm3
        vmovsd  (%rcx,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lsca

.Lsca_end:
        leaq    (%r10,%rsi,8), %r10     /* next row of B */
        incq    %r11
        jmp     .Lk

.Lk_end:
        leaq    (%rcx,%rsi,8), %rcx     /* next row of C */
        leaq    (%r8,%rdx,8), %r8       /* next row of A */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
