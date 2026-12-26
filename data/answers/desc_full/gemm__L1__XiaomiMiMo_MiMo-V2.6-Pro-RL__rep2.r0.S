/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Row-major:  C(i x nj)  <-  beta * C(i x nj) + alpha * A(i x nk) * B(nk x nj)
 *
 * System V AMD64 args:
 *   rdi = ni, rsi = nj, rdx = nk,
 *   xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 */

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %r9,  %rbp              /* rbp = B base                */
        movq    %rdx, %r9               /* r9  = nk (k counter bound)  */
        movq    %r8,  %rbx              /* rbx = A row pointer         */
        movq    %rdi, %r8               /* r8  = rows left             */
        movq    %rcx, %r15              /* r15 = C row pointer         */
        movq    %rsi, %r12              /* r12 = nj                    */
        leaq    (,%rsi,8), %r13         /* r13 = 8*nj                  */
        leaq    (,%rdx,8), %r14         /* r14 = 8*nk                  */

        vbroadcastsd %xmm1, %ymm11      /* ymm11 = beta (all lanes)    */

        .p2align 4
.Lrow:
        testq   %r8, %r8
        jz      .Lend

        /* ---------- C[i][j] *= beta ---------- */
        vcomisd .Lone(%rip), %xmm1      /* skip scaling if beta == 1   */
        jp      .Lscale                 /* unordered (NaN): scale      */
        je      .Lscale_done            /* beta == 1.0: exact no-op    */
.Lscale:
        movq    %r15, %rdi
        movq    %r12, %rsi
        cmpq    $8, %rsi
        jb      .Lscale4
.Lscale8:
        vmovupd (%rdi), %ymm4
        vmovupd 32(%rdi), %ymm7
        vmulpd  %ymm11, %ymm4, %ymm4
        vmulpd  %ymm11, %ymm7, %ymm7
        vmovupd %ymm4, (%rdi)
        vmovupd %ymm7, 32(%rdi)
        addq    $64, %rdi
        subq    $8, %rsi
        cmpq    $8, %rsi
        jae     .Lscale8
.Lscale4:
        cmpq    $4, %rsi
        jb      .Lscale1
        vmovupd (%rdi), %ymm4
        vmulpd  %ymm11, %ymm4, %ymm4
        vmovupd %ymm4, (%rdi)
        addq    $32, %rdi
        subq    $4, %rsi
.Lscale1:
        testq   %rsi, %rsi
        jz      .Lscale_done
.Lscale_tail:
        vmovsd  (%rdi), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4     /* beta * C[i][j]              */
        vmovsd  %xmm4, (%rdi)
        addq    $8, %rdi
        decq    %rsi
        jnz     .Lscale_tail
.Lscale_done:

        /* ---- C[i][j] += alpha * A[i][k] * B[k][j] ---- */
        movq    %rbx, %rcx              /* rcx = &A[i][0]              */
        movq    %rbp, %rdx              /* rdx = &B[0][0]              */
        movq    %r9,  %rsi              /* rsi = k counter (nk)        */
        .p2align 4
.Lk:
        testq   %rsi, %rsi
        jz      .Lk_done

        vmovsd  (%rcx), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5     /* s = alpha * A[i][k]         */
        vbroadcastsd %xmm5, %ymm6       /* ymm6 = s on all lanes       */

        movq    %r15, %rdi              /* rdi = C row pointer         */
        movq    %rdx, %r10              /* r10 = B row pointer         */
        movq    %r12, %r11              /* r11 = j counter (nj)        */
        cmpq    $8, %r11
        jb      .Lacc4
.Lacc8:
        vmovupd (%r10), %ymm4
        vmovupd 32(%r10), %ymm7
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  (%rdi), %ymm4, %ymm4
        vaddpd  32(%rdi), %ymm7, %ymm7
        vmovupd %ymm4, (%rdi)
        vmovupd %ymm7, 32(%rdi)
        addq    $64, %rdi
        addq    $64, %r10
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Lacc8
.Lacc4:
        cmpq    $4, %r11
        jb      .Lacc1
        vmovupd (%r10), %ymm4
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  (%rdi), %ymm4, %ymm4
        vmovupd %ymm4, (%rdi)
        addq    $32, %rdi
        addq    $32, %r10
        subq    $4, %r11
.Lacc1:
        testq   %r11, %r11
        jz      .Lacc_done
.Lacc_tail:
        vmovsd  (%rdi), %xmm4
        vmovsd  (%r10), %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7     /* s * B[k][j]                 */
        vaddsd  %xmm4, %xmm7, %xmm4     /* C[i][j] + ...               */
        vmovsd  %xmm4, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        decq    %r11
        jnz     .Lacc_tail
.Lacc_done:
        addq    $8, %rcx                /* next A[i][k]                */
        addq    %r13, %rdx              /* next row of B               */
        decq    %rsi
        jmp     .Lk
.Lk_done:
        addq    %r13, %r15              /* next row of C               */
        addq    %r14, %rbx              /* next row of A               */
        decq    %r8
        jmp     .Lrow

.Lend:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .rodata
        .align  8
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
