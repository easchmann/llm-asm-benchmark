/* mm3
 *
 *   G = (A * B) * (C * D)
 *
 *   A : ni x nk    B : nk x nj    ->  E = A * B  : ni x nj
 *   C : nj x nm    D : nm x nl    ->  F = C * D  : nj x nl
 *   E : ni x nj    F : nj x nl    ->  G = E * F  : ni x nl
 *
 * All matrices row-major, doubles. E and F are used as scratch and are
 * fully overwritten.  System V AMD64 ABI.
 *
 * Stack frame arguments on entry to mm3:
 *        16(%rbp) = A   24(%rbp) = B   32(%rbp) = F
 *        40(%rbp) = C   48(%rbp) = D   56(%rbp) = G
 *
 * Core routine implemented by the MATMUL macro:
 *   out(m x n) = A(m x K) * B(K x n),  where out is fully overwritten.
 * Uses an "axpy" formulation: for each (i, k) we do
 *   out[i][:] += A[i][k] * B[k][:]
 * with the inner loop vectorised over the row of B / row of out in chunks
 * of 4 doubles, then a scalar tail.  No loads or stores go out of bounds.
 *
 * Register convention on entry to MATMUL:
 *   %r8  = m        %r9  = K        %r10 = n
 *   %r11 = A ptr    %r12 = B ptr    %r13 = out ptr
 * Clobbered by MATMUL:
 *   %rax %rcx %rdx %rsi %rdi %rbx %r14 %ymm0-2 / %xmm0-2
 */

        .text
        .p2align 4

.macro  MATMUL
        /* ---------------- out := zero ---------------- */
        movq    %r8,  %rax
        imulq   %r10, %rax              /* total doubles = m*n */
        movq    %r13, %rcx
        vpxor   %ymm0, %ymm0, %ymm0

        movq    %rax, %rdx
        shrq    $2,   %rdx              /* count of 4-double chunks */
.Lmm_zv\@:
        testq   %rdx, %rdx
        jz      .Lmm_zv_done\@
        vmovupd %ymm0, (%rcx)
        addq    $32,  %rcx
        decq    %rdx
        jmp     .Lmm_zv\@
.Lmm_zv_done\@:

        movq    %rax, %rdx
        andq    $3,   %rdx              /* remaining scalars */
.Lmm_zs\@:
        testq   %rdx, %rdx
        jz      .Lmm_zs_done\@
        movq    $0, (%rcx)              /* zero bit pattern == +0.0 */
        addq    $8, %rcx
        decq    %rdx
        jmp     .Lmm_zs\@
.Lmm_zs_done\@:

        /* ---------------- out += A * B ---------------- */
        xorq    %rbx, %rbx              /* i = 0 */
.Lmm_i\@:
        cmpq    %r8, %rbx
        jge     .Lmm_i_done\@

        movq    %rbx, %rax
        imulq   %r10, %rax
        leaq    (%r13,%rax,8), %rax     /* %rax = &out[i][0] */

        movq    %rbx, %rcx
        imulq   %r9,  %rcx
        leaq    (%r11,%rcx,8), %rcx     /* %rcx = &A[i][0] */

        xorq    %r14, %r14              /* k = 0 */
.Lmm_k\@:
        cmpq    %r9, %r14
        jge     .Lmm_k_done\@

        vmovsd  (%rcx,%r14,8), %xmm0    /* al = A[i][k] */
        vbroadcastsd %xmm0, %ymm0

        movq    %r14, %rdx
        imulq   %r10, %rdx
        leaq    (%r12,%rdx,8), %rdx     /* %rdx = &B[k][0] */

        xorq    %rsi, %rsi              /* j = 0 */
.Lmm_jv\@:
        movq    %rsi, %rdi
        addq    $4, %rdi
        cmpq    %r10, %rdi
        jg      .Lmm_jr\@               /* fewer than 4 left - tail */

        vmovupd (%rdx,%rsi,8), %ymm1    /* B[k][j..j+3] */
        vmovupd (%rax,%rsi,8), %ymm2    /* out[i][j..j+3] */
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%rax,%rsi,8)
        addq    $4, %rsi
        jmp     .Lmm_jv\@

.Lmm_jr\@:
        cmpq    %r10, %rsi
        jge     .Lmm_k_next\@

        vmovsd  (%rdx,%rsi,8), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1
        vmovsd  (%rax,%rsi,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%rax,%rsi,8)
        addq    $1, %rsi
        jmp     .Lmm_jr\@

.Lmm_k_next\@:
        addq    $1, %r14
        jmp     .Lmm_k\@

.Lmm_k_done\@:
        addq    $1, %rbx
        jmp     .Lmm_i\@

.Lmm_i_done\@:
.endm


        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /* Park the register-passed scalars in the frame so the
           register file can be reused by the templated matmul.  */
        movq    %rdi, -48(%rbp)         /* ni */
        movq    %rsi, -56(%rbp)         /* nj */
        movq    %rdx, -64(%rbp)         /* nk */
        movq    %rcx, -72(%rbp)         /* nl */
        movq    %r8,  -80(%rbp)         /* nm */
        movq    %r9,  -88(%rbp)         /* E */

        /* ------------- F = C (nj x nm) * D (nm x nl) ------------- */
        movq    -56(%rbp), %r8          /* m  = nj */
        movq    -80(%rbp), %r9          /* K  = nm */
        movq    -72(%rbp), %r10         /* n  = nl */
        movq    40(%rbp),  %r11         /* A  = C */
        movq    48(%rbp),  %r12         /* B  = D */
        movq    32(%rbp),  %r13         /* out = F */
        MATMUL
        vzeroupper

        /* ------------- E = A (ni x nk) * B (nk x nj) ------------- */
        movq    -48(%rbp), %r8          /* m  = ni */
        movq    -64(%rbp), %r9          /* K  = nk */
        movq    -56(%rbp), %r10         /* n  = nj */
        movq    16(%rbp),  %r11         /* A  = A */
        movq    24(%rbp),  %r12         /* B  = B */
        movq    -88(%rbp), %r13         /* out = E */
        MATMUL
        vzeroupper

        /* ------------- G = E (ni x nj) * F (nj x nl) ------------- */
        movq    -48(%rbp), %r8          /* m  = ni */
        movq    -56(%rbp), %r9          /* K  = nj */
        movq    -72(%rbp), %r10         /* n  = nl */
        movq    -88(%rbp), %r11         /* A  = E */
        movq    32(%rbp),  %r12         /* B  = F */
        movq    56(%rbp),  %r13         /* out = G */
        MATMUL
        vzeroupper

        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
