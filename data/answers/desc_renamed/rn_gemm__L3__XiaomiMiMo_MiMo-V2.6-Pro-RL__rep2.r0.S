/*
 * blend_product:
 *     P(rows x cols) <- t * P + s * ( U(rows x inner) * V(inner x cols) )
 *
 * All three matrices are stored column-major: element (i, j) of a matrix with
 * r rows lives at index j*r + i, i.e. its columns are contiguous.
 *
 * System V AMD64 ABI:
 *     rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows, xmm1 = t, r8 = cols, r9 = inner
 *
 * Loop order:  column j of P  ->  inner index k  ->  row i (vectorised).
 *   For fixed j:  P[:,j] *= t                       (columns are contiguous)
 *                 P[:,j] += sum_k (s*V[k,j]) * U[:,k]
 *   U[:,k] is column k of U (contiguous) and P[:,j] is held in cache while
 *   the inner index k sweeps, so all inner loops run unit-stride.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .p2align 4
        .globl  blend_product
        .type   blend_product, @function
blend_product:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* P base                        */
        movq    %rsi, %r14              /* U base                        */
        movq    %rdx, %r13              /* V base                        */
        movq    %rcx, %r12              /* rows                          */
        movq    %r9,  %rbx              /* inner                         */
        /* %r8 = cols, used as the down-counter over the columns          */

        leaq    (,%r12,8), %rbp         /* rows*8: stride of a P/U column */

        /* Broadcast s (xmm0) and t (xmm1) over four lanes.               */
        subq    $32, %rsp
        vmovsd  %xmm0, (%rsp)           /* s                             */
        vmovsd  %xmm1, 16(%rsp)         /* t                             */
        vbroadcastsd (%rsp),    %ymm14  /* ymm14 = s s s s               */
        vbroadcastsd 16(%rsp),  %ymm13  /* ymm13 = t t t t               */
        vmovsd  16(%rsp), %xmm12        /* xmm12[0] = t (scalar tail)    */

        movq    %r15, %rdi              /* running P column pointer       */
        movq    %r13, %r11              /* running V column pointer       */

/* ---------------------------------------------------------------- */
.Lcols:
        /* ---------- P[:, j] *= t ---------- */
        movq    %rdi, %rdx
        movq    %r12, %rax
        shrq    $2, %rax                /* number of 4-element blocks     */
        testq   %rax, %rax
        je      .Lscale_tail
.Lscale_vec:
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        decq    %rax
        jne     .Lscale_vec
.Lscale_tail:
        movq    %r12, %rax
        andq    $3, %rax                /* rows mod 4                     */
        testq   %rax, %rax
        je      .Lscale_done
.Lscale_s:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        decq    %rax
        jne     .Lscale_s
.Lscale_done:

        /* ---------- P[:, j] += s * U * V[:, j] ---------- */
        movq    %r14, %r10              /* U pointer, k = 0               */
        movq    %r11, %rsi              /* V[k,j] pointer, k = 0          */
        movq    %rbx, %rcx              /* k counter = inner              */
.Lk:
        vbroadcastsd (%rsi), %ymm0      /* ymm0 = V[k,j]                  */
        vmulpd  %ymm14, %ymm0, %ymm0    /* ymm0 = s * V[k,j]              */

        movq    %rdi, %rdx              /* P row pointer                  */
        movq    %r10, %r9               /* U row pointer                  */
        movq    %r12, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        je      .Lacc_tail
.Lacc_vec:
        vmovupd (%rdx), %ymm1           /* P block                        */
        vmovupd (%r9),  %ymm2           /* U block                        */
        vmulpd  %ymm0, %ymm2, %ymm2     /* (s*V[k,j]) * U block           */
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rdx
        addq    $32, %r9
        decq    %rax
        jne     .Lacc_vec
.Lacc_tail:
        movq    %r12, %rax
        andq    $3, %rax
        testq   %rax, %rax
        je      .Lk_next
.Lacc_s:
        vmovsd  (%rdx), %xmm1
        vmovsd  (%r9),  %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rdx
        addq    $8, %r9
        decq    %rax
        jne     .Lacc_s
.Lk_next:
        addq    %rbp, %r10              /* U column k+1: + rows*8         */
        addq    $8,   %rsi              /* V element k+1                  */
        decq    %rcx
        jne     .Lk

        /* ---------- next column ---------- */
        addq    %rbp, %rdi              /* P column j+1: + rows*8         */
        leaq    (%r11,%rbx,8), %r11     /* V column j+1: + inner*8        */
        decq    %r8
        jne     .Lcols

        addq    $32, %rsp
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   blend_product, .-blend_product

        .section .note.GNU-stack,"",@progbits
