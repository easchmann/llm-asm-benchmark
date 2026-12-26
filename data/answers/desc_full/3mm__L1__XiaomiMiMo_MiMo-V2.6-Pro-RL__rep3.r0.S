/*  mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 *      E = A * B     A: ni x nk,  B: nk x nj   ->  E: ni x nj
 *      F = C * D     C: nj x nm,  D: nm x nl   ->  F: nj x nl
 *      G = E * F     E: ni x nj,  F: nj x nl   ->  G: ni x nl
 *
 *  All matrices are row-major.  x86-64, System V ABI, GNU as (AT&T).
 *  AVX (256-bit) is used; no AVX-512, no external calls.
 */

        .text

/* ---------------------------------------------------------------------
 *  GEMM: generic  X (R x C) = sum_k L (R x K) * N (K x C)
 *
 *  Registers used on entry (all live across the macro):
 *      r8  = X row pointer, advances by C each row
 *      r9  = L row pointer, advances by K each row
 *      r14 = N base pointer
 *      r12 = C  (columns of X and N)
 *      r13 = K  (inner dimension)
 *      r15 = R  (number of rows, decremented to 0)
 *  Scratch: rax, rcx, rdx, rsi, rdi, r10, r11, rbx and ymm0-4, ymm8.
 *
 *  The column dimension is processed in blocks of 16 doubles using 4 AVX
 *  accumulators (loaded/stored once per block), the remaining 1..15
 *  columns are done with a simple axpy loop.
 * --------------------------------------------------------------------- */

        .macro  GEMM

        testq   %r15, %r15
        jle     Ldone\@

Lrow\@:
        /* ---- zero the output row (C doubles), vector + scalar tail ---- */
        movq    %r8, %rdi
        movq    %r12, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
Lzvec\@:
        cmpq    $4, %rcx
        jl      Lzsc\@
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     Lzvec\@
Lzsc\@:
        testq   %rcx, %rcx
        jz      Lzdone\@
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     Lzsc\@
Lzdone\@:

        /* ---- column block loop ------------------------------------- */
        xorq    %r10, %r10                 /* cs = 0 */
Lblk\@:
        movq    %r12, %rcx
        subq    %r10, %rcx                 /* remaining columns */
        cmpq    $16, %rcx
        jl      Ltail\@

        leaq    (%r8, %r10, 8), %rdi       /* dest block  */
        leaq    (%r14, %r10, 8), %rsi      /* src block   */
        vmovupd (%rdi), %ymm0
        vmovupd 32(%rdi), %ymm1
        vmovupd 64(%rdi), %ymm2
        vmovupd 96(%rdi), %ymm3

        xorq    %r11, %r11                 /* k = 0 */
Lk\@:
        cmpq    %r13, %r11
        jge     Lkend\@
        vbroadcastsd (%r9, %r11, 8), %ymm8 /* a = L[k] */

        vmovupd (%rsi), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%rsi), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%rsi), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        leaq    (%rsi, %r12, 8), %rsi      /* next row of N */
        incq    %r11
        jmp     Lk\@
Lkend\@:
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        addq    $16, %r10
        jmp     Lblk\@

        /* ---- tail columns (rcx = 1..15) ---------------------------- */
Ltail\@:
        testq   %rcx, %rcx
        jz      Lrowend\@
        leaq    (%r8, %r10, 8), %rdi       /* dest base (fixed) */
        leaq    (%r14, %r10, 8), %rsi      /* src  base (k = 0) */
        xorq    %r11, %r11
Ltk\@:
        cmpq    %r13, %r11
        jge     Lrowend\@
        vbroadcastsd (%r9, %r11, 8), %ymm8 /* a = L[k] */
        movq    %rdi, %rdx
        movq    %rsi, %rax
        movq    %rcx, %rbx

Ltjv\@:
        cmpq    $4, %rbx
        jl      Ltjs\@
        vmovupd (%rdx), %ymm0
        vmovupd (%rax), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %rbx
        jmp     Ltjv\@
Ltjs\@:
        testq   %rbx, %rbx
        jz      Ltjdone\@
        vmovsd  (%rdx), %xmm0
        vmovsd  (%rax), %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %rax
        decq    %rbx
        jmp     Ltjs\@
Ltjdone\@:
        leaq    (%rsi, %r12, 8), %rsi     /* next row of N */
        incq    %r11
        jmp     Ltk\@

        /* ---- next output row -------------------------------------- */
Lrowend\@:
        addq    %r12, %r8                 /* X row += C */
        leaq    (%r9, %r13, 8), %r9       /* L row += K */
        decq    %r15
        jnz     Lrow\@

Ldone\@:
        .endm

/* ---------------------------------------------------------------------
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D,
 *           double *G)
 *
 *  Stack layout (arguments):
 *      rdi ni, rsi nj, rdx nk, rcx nl, r8 nm, r9 E
 *      16(%rbp) A, 24(%rbp) B, 32(%rbp) F
 *      40(%rbp) C, 48(%rbp) D, 56(%rbp) G
 * --------------------------------------------------------------------- */

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                      /* rbp-8  */
        pushq   %r12                      /* rbp-16 */
        pushq   %r13                      /* rbp-24 */
        pushq   %r14                      /* rbp-32 */
        pushq   %r15                      /* rbp-40 */
        subq    $56, %rsp

        movq    %rdi, -48(%rbp)           /* ni */
        movq    %rsi, -56(%rbp)           /* nj */
        movq    %rdx, -64(%rbp)           /* nk */
        movq    %rcx, -72(%rbp)           /* nl */
        movq    %r8, -80(%rbp)            /* nm */
        movq    %r9, -88(%rbp)            /* E  */

        /* -------- E = A * B : (ni x nk)(nk x nj) ------------------ */
        movq    -88(%rbp), %r8            /* X = E */
        movq    16(%rbp), %r9             /* L = A */
        movq    24(%rbp), %r14            /* N = B */
        movq    -48(%rbp), %r15           /* rows = ni */
        movq    -64(%rbp), %r13           /* K = nk */
        movq    -56(%rbp), %r12           /* C = nj */
        GEMM

        /* -------- F = C * D : (nj x nm)(nm x nl) ------------------ */
        movq    32(%rbp), %r8             /* X = F */
        movq    40(%rbp), %r9             /* L = C */
        movq    48(%rbp), %r14            /* N = D */
        movq    -56(%rbp), %r15           /* rows = nj */
        movq    -80(%rbp), %r13           /* K = nm */
        movq    -72(%rbp), %r12           /* C = nl */
        GEMM

        /* -------- G = E * F : (ni x nj)(nj x nl) ------------------ */
        movq    56(%rbp), %r8             /* X = G */
        movq    -88(%rbp), %r9            /* L = E */
        movq    32(%rbp), %r14            /* N = F */
        movq    -48(%rbp), %r15           /* rows = ni */
        movq    -56(%rbp), %r13           /* K = nj */
        movq    -72(%rbp), %r12           /* C = nl */
        GEMM

        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
