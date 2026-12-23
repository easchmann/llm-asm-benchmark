/* call-id: 995654 */
/* G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices row-major.
 */

        .text

/* ------------------------------------------------------------------
 * Generic row-major GEMM (plain product, no accumulation into dst):
 *
 *      Cmat[M x N] = Amat[M x K] * Bmat[K x N]
 *
 * On entry the macro expects:
 *      %rdi = M   (>= 1)
 *      %rsi = N   (>= 1)
 *      %rdx = K   (>= 1)
 *      %r13 = Amat
 *      %r9  = Bmat
 *      %r14 = Cmat
 *
 * Clobbers: rax, rcx, rdi, r8, r11, r12, r13, r14, r15, rbx, rbp,
 *           ymm0-ymm3
 *
 * Loop order i - p - j so that the innermost loop is a contiguous
 * AXPY over a row of B accumulated into a row of C.
 * ------------------------------------------------------------------ */
        .macro  GEMM
        mov     %rsi, %r11              /* r11 = N*8  (row stride of B and C) */
        shl     $3, %r11
        mov     %rdx, %r8               /* r8  = K*8  (row stride of A)       */
        shl     $3, %r8

        test    %rdi, %rdi
        jle     .Lgemm_done\@

.Li_loop\@:
        /* ---- zero the current row of C (N doubles) ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        mov     %r14, %rax
        mov     %rsi, %rcx
.Lz8\@:
        cmp     $8, %rcx
        jl      .Lz4\@
        vmovupd %ymm0, (%rax)
        vmovupd %ymm0, 32(%rax)
        add     $64, %rax
        sub     $8, %rcx
        jmp     .Lz8\@
.Lz4\@:
        cmp     $4, %rcx
        jl      .Lz1\@
        vmovupd %ymm0, (%rax)
        add     $32, %rax
        sub     $4, %rcx
.Lz1\@:
        test    %rcx, %rcx
        jle     .Lzdone\@
.Lz1l\@:
        vmovsd  %xmm0, (%rax)
        add     $8, %rax
        dec     %rcx
        jnz     .Lz1l\@
.Lzdone\@:

        /* ---- loop over p = 0 .. K-1 ---- */
        mov     %r9,  %r15              /* Brow = Bmat            */
        mov     %r13, %rbx              /* &A[i][0]               */
        mov     %rdx, %rbp              /* p counter              */
.Lp_loop\@:
        vbroadcastsd (%rbx), %ymm1      /* ymm1 = A[i][p]         */

        mov     %r14, %rax              /* Crow                   */
        mov     %r15, %rcx              /* Brow                   */
        mov     %rsi, %r12              /* j counter              */

.Lj8\@:
        cmp     $8, %r12
        jl      .Lj4\@
        vmovupd (%rcx), %ymm2
        vmovupd 32(%rcx), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax), %ymm2, %ymm2
        vaddpd  32(%rax), %ymm3, %ymm3
        vmovupd %ymm2, (%rax)
        vmovupd %ymm3, 32(%rax)
        add     $64, %rax
        add     $64, %rcx
        sub     $8, %r12
        jmp     .Lj8\@
.Lj4\@:
        cmp     $4, %r12
        jl      .Lj1\@
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        add     $32, %rax
        add     $32, %rcx
        sub     $4, %r12
.Lj1\@:
        test    %r12, %r12
        jle     .Ljdone\@
.Lj1l\@:
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax), %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)
        add     $8, %rax
        add     $8, %rcx
        dec     %r12
        jnz     .Lj1l\@
.Ljdone\@:

        add     $8, %rbx                /* next element of A row  */
        add     %r11, %r15              /* Brow += N*8            */
        dec     %rbp
        jnz     .Lp_loop\@

        add     %r8,  %r13              /* Arow += K*8            */
        add     %r11, %r14              /* Crow += N*8            */
        dec     %rdi
        jnz     .Li_loop\@
.Lgemm_done\@:
        .endm

/* ------------------------------------------------------------------ */

        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp

        /* incoming stack arguments (after 48 bytes of pushes + 64 local):
         *   120(%rsp) = A
         *   128(%rsp) = B
         *   136(%rsp) = F
         *   144(%rsp) = C
         *   152(%rsp) = D
         *   160(%rsp) = G
         *
         * local slots:
         *   0  = ni   8  = nj   16 = nk   24 = nl
         *   32 = nm   40 = E    48 = F    56 = G
         */
        mov     %rdi, 0(%rsp)           /* ni */
        mov     %rsi, 8(%rsp)           /* nj */
        mov     %rdx, 16(%rsp)          /* nk */
        mov     %rcx, 24(%rsp)          /* nl */
        mov     %r8,  32(%rsp)          /* nm */
        mov     %r9,  40(%rsp)          /* E  */
        mov     136(%rsp), %rax
        mov     %rax, 48(%rsp)          /* F  */
        mov     160(%rsp), %rax
        mov     %rax, 56(%rsp)          /* G  */

        /* ---------- E = A * B   (ni x nj = ni x nk * nk x nj) ---------- */
        mov     0(%rsp),   %rdi         /* M = ni */
        mov     8(%rsp),   %rsi         /* N = nj */
        mov     16(%rsp),  %rdx         /* K = nk */
        mov     120(%rsp), %r13         /* A      */
        mov     128(%rsp), %r9          /* B      */
        mov     40(%rsp),  %r14         /* E      */
        GEMM

        /* ---------- F = C * D   (nj x nl = nj x nm * nm x nl) ---------- */
        mov     8(%rsp),   %rdi         /* M = nj */
        mov     24(%rsp),  %rsi         /* N = nl */
        mov     32(%rsp),  %rdx         /* K = nm */
        mov     144(%rsp), %r13         /* C      */
        mov     152(%rsp), %r9          /* D      */
        mov     48(%rsp),  %r14         /* F      */
        GEMM

        /* ---------- G = E * F   (ni x nl = ni x nj * nj x nl) ---------- */
        mov     0(%rsp),   %rdi         /* M = ni */
        mov     24(%rsp),  %rsi         /* N = nl */
        mov     8(%rsp),   %rdx         /* K = nj */
        mov     40(%rsp),  %r13         /* E      */
        mov     48(%rsp),  %r9          /* F      */
        mov     56(%rsp),  %r14         /* G      */
        GEMM

        vzeroupper
        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
