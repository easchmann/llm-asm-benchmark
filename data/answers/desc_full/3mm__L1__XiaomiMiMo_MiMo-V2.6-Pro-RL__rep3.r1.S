/*  mm3(long ni, long nj, long nk, long nl, long nm,
 *      double *E, const double *A, const double *B,
 *      double *F, const double *C, const double *D,
 *      double *G)
 *
 *      E = A * B   : (ni x nk)(nk x nj) -> ni x nj
 *      F = C * D   : (nj x nm)(nm x nl) -> nj x nl
 *      G = E * F   : (ni x nj)(nj x nl) -> ni x nl
 *
 *  All matrices are row-major: element (i,j) of a matrix with c
 *  columns lies at index i*c + j.
 *
 *  x86-64, System V AMD64 ABI, GNU as (AT&T syntax), Linux.
 *  AVX (256-bit) is used, no AVX-512, no external calls.
 */

        .text

/* ---------------------------------------------------------------------
 *  Generic GEMM:   X (R x C) += sum_k  L (R x K) * N (K x C)
 *
 *  Registers live on entry to the macro body:
 *      r8  = X current row pointer (byte address)
 *      r9  = L current row pointer (byte address)
 *      r14 = N base pointer (byte address)
 *      r12 = C  (columns per row of X and of N), element count
 *      r13 = K  (inner dimension), element count
 *      r15 = R  (number of rows left)
 *
 *  Clobbers: rax, rcx, rdx, rsi, rdi, r10, r11, rbx, ymm0-ymm4, ymm8.
 *
 *  The output row is first zeroed; columns are handled in blocks of 16
 *  doubles with 4 AVX accumulators, and the remaining 1..15 columns run
 *  through a vector+scalar inner loop.
 * --------------------------------------------------------------------- */

        .macro  GEMM

        testq   %r15, %r15
        jle     Ldone\@

Lrow\@:
        /* ---- zero the output row, C elements (C*8 bytes) ---------- */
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

        /* ---- column block loop (16 columns at a time) ------------- */
        xorq    %r10, %r10                 /* cs = column offset */
Lblk\@:
        movq    %r12, %rcx
        subq    %r10, %rcx                 /* columns remaining */
        cmpq    $16, %rcx
        jl      Ltail\@

        leaq    (%r8, %r10, 8), %rdi       /* dest block  */
        leaq    (%r14, %r10, 8), %rsi      /* src  block  */
        vmovupd (%rdi), %ymm0
        vmovupd 32(%rdi), %ymm1
        vmovupd 64(%rdi), %ymm2
        vmovupd 96(%rdi), %ymm3

        xorq    %r11, %r11                 /* k = 0 */
Lk\@:
        cmpq    %r13, %r11
        jge     Lkend\@
        vbroadcastsd (%r9, %r11, 8), %ymm8 /* a = L[row][k] */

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

        leaq    (%rsi, %r12, 8), %rsi      /* next row of N (C*8 bytes) */
        incq    %r11
        jmp     Lk\@
Lkend\@:
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        addq    $16, %r10
        jmp     Lblk\@

        /* ---- tail columns (rcx = 1..15 remaining) ----------------- */
Ltail\@:
        testq   %rcx, %rcx
        jz      Lrowend\@
        leaq    (%r8, %r10, 8), %rdi       /* dest base (row + cs)  */
        leaq    (%r14, %r10, 8), %rsi      /* src  base (k = 0)     */
        xorq    %r11, %r11
Ltk\@:
        cmpq    %r13, %r11
        jge     Lrowend\@
        vbroadcastsd (%r9, %r11, 8), %ymm8 /* a = L[row][k] */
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
        leaq    (%rsi, %r12, 8), %rsi      /* next row of N (C*8 bytes) */
        incq    %r11
        jmp     Ltk\@

        /* ---- next output row -------------------------------------- */
Lrowend\@:
        leaq    (%r8, %r12, 8), %r8        /* X row += C elements = C*8 bytes */
        leaq    (%r9, %r13, 8), %r9        /* L row += K elements = K*8 bytes */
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
 *  Register args: rdi ni, rsi nj, rdx nk, rcx nl, r8 nm, r9 E
 *  Stack args:    16(%rbp) A, 24(%rbp) B, 32(%rbp) F,
 *                 40(%rbp) C, 48(%rbp) D, 56(%rbp) G
 * --------------------------------------------------------------------- */

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                      /* rbp-8   */
        pushq   %r12                      /* rbp-16  */
        pushq   %r13                      /* rbp-24  */
        pushq   %r14                      /* rbp-32  */
        pushq   %r15                      /* rbp-40  */
        subq    $56, %rsp                 /* spill area rbp-40 ... rbp-96 */

        movq    %rdi, -48(%rbp)           /* ni */
        movq    %rsi, -56(%rbp)           /* nj */
        movq    %rdx, -64(%rbp)           /* nk */
        movq    %rcx, -72(%rbp)           /* nl */
        movq    %r8, -80(%rbp)            /* nm */
        movq    %r9, -88(%rbp)            /* E  */

        /* -------- E = A * B : (ni x nk) (nk x nj) ----------------- */
        movq    -88(%rbp), %r8            /* X = E */
        movq    16(%rbp), %r9             /* L = A */
        movq    24(%rbp), %r14            /* N = B */
        movq    -48(%rbp), %r15           /* rows = ni */
        movq    -64(%rbp), %r13           /* K = nk */
        movq    -56(%rbp), %r12           /* C = nj */
        GEMM

        /* -------- F = C * D : (nj x nm) (nm x nl) ----------------- */
        movq    32(%rbp), %r8             /* X = F */
        movq    40(%rbp), %r9             /* L = C */
        movq    48(%rbp), %r14            /* N = D */
        movq    -56(%rbp), %r15           /* rows = nj */
        movq    -80(%rbp), %r13           /* K = nm */
        movq    -72(%rbp), %r12           /* C = nl */
        GEMM

        /* -------- G = E * F : (ni x nj) (nj x nl) ----------------- */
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
