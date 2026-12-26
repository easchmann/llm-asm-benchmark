/* mm3: G = (A B)(C D)
 *
 *   void mm3(long ni, long nj, long nk, long nl, long nm,
 *            double *E, const double *A, const double *B,
 *            double *F, const double *C, const double *D, double *G)
 *
 * System V calling convention:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 * Stack arguments (note the parameter order ... B, F, C, D, G):
 *   8(%rsp)  = A          -> 16(%rbp) after prologue
 *   16(%rsp) = B          -> 24(%rbp)
 *   24(%rsp) = F          -> 32(%rbp)
 *   32(%rsp) = C          -> 40(%rbp)
 *   40(%rsp) = D          -> 48(%rbp)
 *   48(%rsp) = G          -> 56(%rbp)
 *
 * Strategy: three explicit products, E = A B, F = C D, G = E F.
 * Each product uses the same loop nest:
 *   for i in [0, M):
 *     P[i,j] = X[i,0] * Y[0,j]                (k = 0, initialization)
 *     for k in [1, K):  P[i,j] += X[i,k] * Y[k,j]
 * with the j loop done 4 doubles at a time using 256-bit AVX plus a
 * scalar tail.  No FMA, no calls, no AVX-512.
 */

        .text

/*
 * MATMUL: P = X * Y
 *   MREG = rows of P (M), NREG = columns of P (N), KREG = inner dim (K)
 *   XSRC = address of X base, YSRC = address of Y base, PSRC = address of P base
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm0-ymm2.
 * Preserves MREG, NREG, KREG (must be callee-saved regs) and rbp.
 */
.macro MATMUL MREG, NREG, KREG, XSRC, YSRC, PSRC
        mov     \MREG, %r10             /* row counter */
        mov     \XSRC, %r11             /* current X row pointer */
        mov     \YSRC, %r9              /* Y base (k = 0 row) */
        mov     \PSRC, %rax             /* current P row pointer */
        mov     \NREG, %rdi
        shr     $2, %rdi                /* number of full 4-double groups */

.Lmm_row\@:
        mov     %r9, %r8                /* r8 = Y row pointer for this k */

        /* ---- k = 0: P[i,j] = X[i,0] * Y[0,j] ---- */
        vbroadcastsd (%r11), %ymm0      /* X[i,0] in all 4 lanes */
        xor     %esi, %esi              /* byte offset */
        mov     %rdi, %rdx
        shl     $5, %rdx                /* vector byte limit = 32 * groups */
        test    %rdx, %rdx
        je      .Lmm_init_tail\@
.Lmm_init_vec\@:
        vmovupd (%r8,%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vmovupd %ymm1, (%rax,%rsi)
        add     $32, %rsi
        cmp     %rsi, %rdx
        jne     .Lmm_init_vec\@
.Lmm_init_tail\@:                       /* N & 3 scalar elements */
        mov     \NREG, %rdx
        and     $3, %rdx
        je      .Lmm_init_done\@
.Lmm_init_tloop\@:
        vmovsd  (%r8,%rsi), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1
        vmovsd  %xmm1, (%rax,%rsi)
        add     $8, %rsi
        dec     %rdx
        jne     .Lmm_init_tloop\@
.Lmm_init_done\@:

        /* ---- k = 1 .. K-1: P[i,j] += X[i,k] * Y[k,j] ---- */
        mov     \KREG, %rcx
        dec     %rcx                    /* remaining k passes = K - 1 */
        je      .Lmm_row_done\@
.Lmm_k_loop\@:
        lea     (%r8,\NREG,8), %r8      /* advance Y row by 8*N bytes */
        mov     \KREG, %rdx
        sub     %rcx, %rdx              /* current k index (1 .. K-1) */
        vbroadcastsd (%r11,%rdx,8), %ymm0
        xor     %esi, %esi
        mov     %rdi, %rdx
        shl     $5, %rdx
        test    %rdx, %rdx
        je      .Lmm_acc_tail\@
.Lmm_acc_vec\@:
        vmovupd (%r8,%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  (%rax,%rsi), %ymm1, %ymm1
        vmovupd %ymm1, (%rax,%rsi)
        add     $32, %rsi
        cmp     %rsi, %rdx
        jne     .Lmm_acc_vec\@
.Lmm_acc_tail\@:
        mov     \NREG, %rdx
        and     $3, %rdx
        je      .Lmm_acc_done\@
.Lmm_acc_tloop\@:
        vmovsd  (%r8,%rsi), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1
        vaddsd  (%rax,%rsi), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax,%rsi)
        add     $8, %rsi
        dec     %rdx
        jne     .Lmm_acc_tloop\@
.Lmm_acc_done\@:
        dec     %rcx
        jne     .Lmm_k_loop\@
.Lmm_row_done\@:
        lea     (%r11,\KREG,8), %r11    /* next X row: += 8*K */
        lea     (%rax,\NREG,8), %rax    /* next P row: += 8*N */
        dec     %r10
        jne     .Lmm_row\@
.endm

        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $24, %rsp               /* local slot at -48(%rbp) */

        /* keep all five dimensions in callee-saved registers */
        mov     %rdi, %r12              /* ni */
        mov     %rsi, %r13              /* nj */
        mov     %rdx, %r14              /* nk */
        mov     %rcx, %r15              /* nl */
        mov     %r8,  %rbx              /* nm */
        mov     %r9,  -48(%rbp)         /* E pointer (frees r9) */

        /* E(ni x nj) = A(ni x nk) * B(nk x nj)
         *   A = 16(%rbp), B = 24(%rbp) */
        MATMUL  %r12, %r13, %r14, 16(%rbp), 24(%rbp), -48(%rbp)

        /* F(nj x nl) = C(nj x nm) * D(nm x nl)
         *   C = 40(%rbp), D = 48(%rbp), F = 32(%rbp) */
        MATMUL  %r13, %r15, %rbx, 40(%rbp), 48(%rbp), 32(%rbp)

        /* G(ni x nl) = E(ni x nj) * F(nj x nl)
         *   F = 32(%rbp), G = 56(%rbp) */
        MATMUL  %r12, %r15, %r13, -48(%rbp), 32(%rbp), 56(%rbp)

        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        vzeroupper
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
