/* call-id: 275343 */
/* void gemm(long ni, long nj, long nk, double alpha, double beta,
             double *C, const double *A, const double *B)

   rdi = ni, rsi = nj, rdx = nk,
   xmm0 = alpha, xmm1 = beta,
   rcx = C, r8 = A, r9 = B
*/

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* broadcast alpha and beta */
        vbroadcastsd %xmm0, %ymm14          /* alpha in all lanes */
        vbroadcastsd %xmm1, %ymm15          /* beta  in all lanes */

        mov     %rcx, %r10                  /* r10 = current C row   */
        mov     %r8,  %r11                  /* r11 = current A row   */

        mov     %rsi, %r12
        shl     $3, %r12                    /* r12 = nj*8 (row stride of B and C) */

        mov     %rdi, %r13                  /* r13 = i counter */

/* ---------------------------------------------------------------- */
.Lrow_loop:
        /* ---- C[i][*] *= beta ---- */
        mov     %r10, %rax                  /* pointer into C row */
        mov     %rsi, %rbx                  /* remaining columns  */

.Lscale8:
        cmp     $8, %rbx
        jl      .Lscale4
        vmulpd  (%rax), %ymm15, %ymm0
        vmulpd  32(%rax), %ymm15, %ymm1
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        add     $64, %rax
        sub     $8, %rbx
        jmp     .Lscale8

.Lscale4:
        cmp     $4, %rbx
        jl      .Lscale_tail
        vmulpd  (%rax), %ymm15, %ymm0
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        sub     $4, %rbx

.Lscale_tail:
        test    %rbx, %rbx
        jz      .Lscale_done
.Lscale_tail_loop:
        vmulsd  (%rax), %xmm15, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        dec     %rbx
        jnz     .Lscale_tail_loop
.Lscale_done:

        /* ---- k loop ---- */
        mov     %rdx, %r14                  /* k counter          */
        mov     %r9,  %r15                  /* B row pointer      */
        mov     %r11, %rbx                  /* &A[i][0]           */

.Lk_loop:
        vbroadcastsd (%rbx), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm13      /* ymm13 = alpha*A[i][k] */

        mov     %r10, %rax                  /* C pointer */
        mov     %r15, %r8                   /* B pointer */
        mov     %rsi, %rcx                  /* j counter */

.Linner16:
        cmp     $16, %rcx
        jl      .Linner8
        vmovupd (%r8), %ymm0
        vmovupd 32(%r8), %ymm1
        vmovupd 64(%r8), %ymm2
        vmovupd 96(%r8), %ymm3
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vmulpd  %ymm13, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm3, %ymm3
        vaddpd  (%rax), %ymm0, %ymm0
        vaddpd  32(%rax), %ymm1, %ymm1
        vaddpd  64(%rax), %ymm2, %ymm2
        vaddpd  96(%rax), %ymm3, %ymm3
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm2, 64(%rax)
        vmovupd %ymm3, 96(%rax)
        add     $128, %r8
        add     $128, %rax
        sub     $16, %rcx
        jmp     .Linner16

.Linner8:
        cmp     $8, %rcx
        jl      .Linner4
        vmovupd (%r8), %ymm0
        vmovupd 32(%r8), %ymm1
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vaddpd  (%rax), %ymm0, %ymm0
        vaddpd  32(%rax), %ymm1, %ymm1
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        add     $64, %r8
        add     $64, %rax
        sub     $8, %rcx

.Linner4:
        cmp     $4, %rcx
        jl      .Linner_tail
        vmovupd (%r8), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vaddpd  (%rax), %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        add     $32, %r8
        add     $32, %rax
        sub     $4, %rcx

.Linner_tail:
        test    %rcx, %rcx
        jz      .Linner_done
.Linner_tail_loop:
        vmovsd  (%r8), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm0
        vaddsd  (%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %r8
        add     $8, %rax
        dec     %rcx
        jnz     .Linner_tail_loop
.Linner_done:

        add     %r12, %r15                  /* B += nj (next k row)  */
        add     $8, %rbx                    /* next A[i][k]          */
        dec     %r14
        jnz     .Lk_loop

        add     %r12, %r10                  /* C += nj  */
        lea     (%r11,%rdx,8), %r11         /* A += nk  */
        dec     %r13
        jnz     .Lrow_loop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
