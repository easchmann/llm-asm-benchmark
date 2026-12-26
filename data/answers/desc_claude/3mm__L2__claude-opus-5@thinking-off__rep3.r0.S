/* ============================================================
   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G)

   Computes G = (A*B) * (C*D), row-major, via
     E (ni x nj) = A (ni x nk) * B (nk x nj)
     F (nj x nl) = C (nj x nm) * D (nm x nl)
     G (ni x nl) = E (ni x nj) * F (nj x nl)

   SSE2 / AVX / AVX2 only.  No FMA, no AVX-512, no calls.
   ============================================================ */

        .text
        .globl  mm3
        .type   mm3, @function

/* frame locals, rbp-relative (reserved area below pushed regs) */
#define M_      -8(%rbp)
#define K_      -16(%rbp)
#define N_      -24(%rbp)
#define LB_     -32(%rbp)
#define RB_     -40(%rbp)
#define OB_     -48(%rbp)
#define NI_     -56(%rbp)
#define NJ_     -64(%rbp)
#define NK_     -72(%rbp)
#define NL_     -80(%rbp)
#define NM_     -88(%rbp)
#define EP_     -96(%rbp)
#define AP_     -104(%rbp)
#define BP_     -112(%rbp)
#define FP_     -120(%rbp)
#define CP_     -128(%rbp)
#define DP_     -136(%rbp)
#define GP_     -144(%rbp)
#define L0_     -152(%rbp)
#define L1_     -160(%rbp)
#define L2_     -168(%rbp)
#define L3_     -176(%rbp)

/* --------------------------------------------------------------------
   Out(M x N) = L(M x K) * R(K x N), overwriting Out.
   Reads M_, K_, N_, LB_, RB_, OB_.  Inlined textually (no call).

   Blocks of 4 output rows; for each k, broadcast L[i+t,k] and do
   Out[i+t, n:] += a_t * R[k, n:], n-loop unrolled 16 doubles wide
   (then 4-wide, then scalar).  Each R vector load is reused by all
   4 accumulating rows.
   -------------------------------------------------------------------- */
.macro GEMM_BODY id

        movq    M_, %r12                /* M */
        testq   %r12, %r12
        jle     990\id\()f
        movq    N_, %r14                /* N */
        testq   %r14, %r14
        jle     990\id\()f

        movq    %r14, %r15
        shlq    $3, %r15                /* row stride bytes = N*8 */

        xorq    %r13, %r13              /* i = 0 */

900\id:  /* ---- row-block loop ---- */
        cmpq    %r12, %r13
        jge     990\id\()f

        movq    %r12, %rbx              /* nr = min(4, M-i) */
        subq    %r13, %rbx
        cmpq    $4, %rbx
        jle     901\id\()f
        movq    $4, %rbx
901\id:

        /* output row pointers; unused ones alias row 0 and are
           never stored to (all stores are guarded on rbx). */
        movq    %r13, %rax
        imulq   %r15, %rax
        addq    OB_, %rax
        movq    %rax, %rdi              /* o0 */
        movq    %rax, %rsi
        movq    %rax, %r8
        movq    %rax, %r9
        cmpq    $2, %rbx
        jl      902\id\()f
        addq    %r15, %rsi              /* o1 */
        cmpq    $3, %rbx
        jl      902\id\()f
        leaq    (%rsi,%r15), %r8        /* o2 */
        cmpq    $4, %rbx
        jl      902\id\()f
        leaq    (%r8,%r15), %r9         /* o3 */
902\id:

        /* ---- zero this block's rows ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rcx, %rcx
        movq    %r14, %rdx
        andq    $-4, %rdx
910\id:
        cmpq    %rdx, %rcx
        jge     911\id\()f
        vmovupd %ymm0, (%rdi,%rcx,8)
        cmpq    $2, %rbx
        jl      919\id\()f
        vmovupd %ymm0, (%rsi,%rcx,8)
        cmpq    $3, %rbx
        jl      919\id\()f
        vmovupd %ymm0, (%r8,%rcx,8)
        cmpq    $4, %rbx
        jl      919\id\()f
        vmovupd %ymm0, (%r9,%rcx,8)
919\id:
        addq    $4, %rcx
        jmp     910\id\()b
911\id:
        cmpq    %r14, %rcx
        jge     913\id\()f
912\id:
        movq    $0, (%rdi,%rcx,8)
        cmpq    $2, %rbx
        jl      918\id\()f
        movq    $0, (%rsi,%rcx,8)
        cmpq    $3, %rbx
        jl      918\id\()f
        movq    $0, (%r8,%rcx,8)
        cmpq    $4, %rbx
        jl      918\id\()f
        movq    $0, (%r9,%rcx,8)
918\id:
        incq    %rcx
        cmpq    %r14, %rcx
        jl      912\id\()b
913\id:

        /* ---- set up L row pointers ---- */
        movq    K_, %r11                /* K */
        testq   %r11, %r11
        jle     980\id\()f

        movq    %r11, %rax
        shlq    $3, %rax                /* L row stride bytes = K*8 */
        movq    %r13, %rcx
        imulq   %rax, %rcx
        addq    LB_, %rcx               /* &L[i,0] */
        movq    %rcx, L0_
        movq    %rcx, L1_
        movq    %rcx, L2_
        movq    %rcx, L3_
        movq    %rcx, %rdx
        cmpq    $2, %rbx
        jl      903\id\()f
        addq    %rax, %rdx
        movq    %rdx, L1_
        cmpq    $3, %rbx
        jl      903\id\()f
        addq    %rax, %rdx
        movq    %rdx, L2_
        cmpq    $4, %rbx
        jl      903\id\()f
        addq    %rax, %rdx
        movq    %rdx, L3_
903\id:

        movq    RB_, %r10               /* &R[0,0] */
        xorq    %rcx, %rcx              /* k = 0 */

920\id:  /* ---- k loop ---- */
        movq    L0_, %rax
        vbroadcastsd (%rax,%rcx,8), %ymm12
        movq    L1_, %rax
        vbroadcastsd (%rax,%rcx,8), %ymm13
        movq    L2_, %rax
        vbroadcastsd (%rax,%rcx,8), %ymm14
        movq    L3_, %rax
        vbroadcastsd (%rax,%rcx,8), %ymm15

        xorq    %rdx, %rdx              /* n = 0 */

        movq    %r14, %rax
        subq    $16, %rax
        js      931\id\()f
930\id:
        cmpq    %rax, %rdx
        jg      931\id\()f

        vmovupd (%r10,%rdx,8),   %ymm0
        vmovupd 32(%r10,%rdx,8), %ymm1
        vmovupd 64(%r10,%rdx,8), %ymm2
        vmovupd 96(%r10,%rdx,8), %ymm3

        vmulpd  %ymm12, %ymm0, %ymm4
        vmulpd  %ymm12, %ymm1, %ymm5
        vmulpd  %ymm12, %ymm2, %ymm6
        vmulpd  %ymm12, %ymm3, %ymm7
        vaddpd  (%rdi,%rdx,8),   %ymm4, %ymm4
        vaddpd  32(%rdi,%rdx,8), %ymm5, %ymm5
        vaddpd  64(%rdi,%rdx,8), %ymm6, %ymm6
        vaddpd  96(%rdi,%rdx,8), %ymm7, %ymm7
        vmovupd %ymm4, (%rdi,%rdx,8)
        vmovupd %ymm5, 32(%rdi,%rdx,8)
        vmovupd %ymm6, 64(%rdi,%rdx,8)
        vmovupd %ymm7, 96(%rdi,%rdx,8)

        cmpq    $2, %rbx
        jl      939\id\()f
        vmulpd  %ymm13, %ymm0, %ymm4
        vmulpd  %ymm13, %ymm1, %ymm5
        vmulpd  %ymm13, %ymm2, %ymm6
        vmulpd  %ymm13, %ymm3, %ymm7
        vaddpd  (%rsi,%rdx,8),   %ymm4, %ymm4
        vaddpd  32(%rsi,%rdx,8), %ymm5, %ymm5
        vaddpd  64(%rsi,%rdx,8), %ymm6, %ymm6
        vaddpd  96(%rsi,%rdx,8), %ymm7, %ymm7
        vmovupd %ymm4, (%rsi,%rdx,8)
        vmovupd %ymm5, 32(%rsi,%rdx,8)
        vmovupd %ymm6, 64(%rsi,%rdx,8)
        vmovupd %ymm7, 96(%rsi,%rdx,8)

        cmpq    $3, %rbx
        jl      939\id\()f
        vmulpd  %ymm14, %ymm0, %ymm4
        vmulpd  %ymm14, %ymm1, %ymm5
        vmulpd  %ymm14, %ymm2, %ymm6
        vmulpd  %ymm14, %ymm3, %ymm7
        vaddpd  (%r8,%rdx,8),   %ymm4, %ymm4
        vaddpd  32(%r8,%rdx,8), %ymm5, %ymm5
        vaddpd  64(%r8,%rdx,8), %ymm6, %ymm6
        vaddpd  96(%r8,%rdx,8), %ymm7, %ymm7
        vmovupd %ymm4, (%r8,%rdx,8)
        vmovupd %ymm5, 32(%r8,%rdx,8)
        vmovupd %ymm6, 64(%r8,%rdx,8)
        vmovupd %ymm7, 96(%r8,%rdx,8)

        cmpq    $4, %rbx
        jl      939\id\()f
        vmulpd  %ymm15, %ymm0, %ymm4
        vmulpd  %ymm15, %ymm1, %ymm5
        vmulpd  %ymm15, %ymm2, %ymm6
        vmulpd  %ymm15, %ymm3, %ymm7
        vaddpd  (%r9,%rdx,8),   %ymm4, %ymm4
        vaddpd  32(%r9,%rdx,8), %ymm5, %ymm5
        vaddpd  64(%r9,%rdx,8), %ymm6, %ymm6
        vaddpd  96(%r9,%rdx,8), %ymm7, %ymm7
        vmovupd %ymm4, (%r9,%rdx,8)
        vmovupd %ymm5, 32(%r9,%rdx,8)
        vmovupd %ymm6, 64(%r9,%rdx,8)
        vmovupd %ymm7, 96(%r9,%rdx,8)
939\id:
        addq    $16, %rdx
        jmp     930\id\()b
931\id:

        /* ---- 4-wide ---- */
        movq    %r14, %rax
        subq    $4, %rax
        js      941\id\()f
940\id:
        cmpq    %rax, %rdx
        jg      941\id\()f
        vmovupd (%r10,%rdx,8), %ymm0
        vmulpd  %ymm12, %ymm0, %ymm4
        vaddpd  (%rdi,%rdx,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rdi,%rdx,8)
        cmpq    $2, %rbx
        jl      949\id\()f
        vmulpd  %ymm13, %ymm0, %ymm5
        vaddpd  (%rsi,%rdx,8), %ymm5, %ymm5
        vmovupd %ymm5, (%rsi,%rdx,8)
        cmpq    $3, %rbx
        jl      949\id\()f
        vmulpd  %ymm14, %ymm0, %ymm6
        vaddpd  (%r8,%rdx,8), %ymm6, %ymm6
        vmovupd %ymm6, (%r8,%rdx,8)
        cmpq    $4, %rbx
        jl      949\id\()f
        vmulpd  %ymm15, %ymm0, %ymm7
        vaddpd  (%r9,%rdx,8), %ymm7, %ymm7
        vmovupd %ymm7, (%r9,%rdx,8)
949\id:
        addq    $4, %rdx
        jmp     940\id\()b
941\id:

        /* ---- scalar tail ---- */
950\id:
        cmpq    %r14, %rdx
        jge     951\id\()f
        vmovsd  (%r10,%rdx,8), %xmm0
        vmulsd  %xmm12, %xmm0, %xmm4
        vaddsd  (%rdi,%rdx,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi,%rdx,8)
        cmpq    $2, %rbx
        jl      959\id\()f
        vmulsd  %xmm13, %xmm0, %xmm5
        vaddsd  (%rsi,%rdx,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%rsi,%rdx,8)
        cmpq    $3, %rbx
        jl      959\id\()f
        vmulsd  %xmm14, %xmm0, %xmm6
        vaddsd  (%r8,%rdx,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r8,%rdx,8)
        cmpq    $4, %rbx
        jl      959\id\()f
        vmulsd  %xmm15, %xmm0, %xmm7
        vaddsd  (%r9,%rdx,8), %xmm7, %xmm7
        vmovsd  %xmm7, (%r9,%rdx,8)
959\id:
        incq    %rdx
        jmp     950\id\()b
951\id:

        addq    %r15, %r10              /* next row of R */
        incq    %rcx
        cmpq    %r11, %rcx
        jl      920\id\()b

980\id:
        addq    $4, %r13
        jmp     900\id\()b

990\id:
.endm

/* ==================================================================== */

mm3:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $208, %rsp
        andq    $-32, %rsp              /* align locals/stack */

        /* stack args: 6 pushes + ret addr above rbp.
           rbp points at saved rbp; return address at 8(%rbp);
           5 saved regs at 16..48(%rbp); stack args start at 56(%rbp). */
        movq    %rdi, NI_
        movq    %rsi, NJ_
        movq    %rdx, NK_
        movq    %rcx, NL_
        movq    %r8,  NM_
        movq    %r9,  EP_
        movq    56(%rbp), %rax          /* A */
        movq    %rax, AP_
        movq    64(%rbp), %rax          /* B */
        movq    %rax, BP_
        movq    72(%rbp), %rax          /* F */
        movq    %rax, FP_
        movq    80(%rbp), %rax          /* C */
        movq    %rax, CP_
        movq    88(%rbp), %rax          /* D */
        movq    %rax, DP_
        movq    96(%rbp), %rax          /* G */
        movq    %rax, GP_

        /* E = A * B : (ni x nk)(nk x nj) */
        movq    NI_, %rax
        movq    %rax, M_
        movq    NK_, %rax
        movq    %rax, K_
        movq    NJ_, %rax
        movq    %rax, N_
        movq    AP_, %rax
        movq    %rax, LB_
        movq    BP_, %rax
        movq    %rax, RB_
        movq    EP_, %rax
        movq    %rax, OB_
        GEMM_BODY 1

        /* F = C * D : (nj x nm)(nm x nl) */
        movq    NJ_, %rax
        movq    %rax, M_
        movq    NM_, %rax
        movq    %rax, K_
        movq    NL_, %rax
        movq    %rax, N_
        movq    CP_, %rax
        movq    %rax, LB_
        movq    DP_, %rax
        movq    %rax, RB_
        movq    FP_, %rax
        movq    %rax, OB_
        GEMM_BODY 2

        /* G = E * F : (ni x nj)(nj x nl) */
        movq    NI_, %rax
        movq    %rax, M_
        movq    NJ_, %rax
        movq    %rax, K_
        movq    NL_, %rax
        movq    %rax, N_
        movq    EP_, %rax
        movq    %rax, LB_
        movq    FP_, %rax
        movq    %rax, RB_
        movq    GP_, %rax
        movq    %rax, OB_
        GEMM_BODY 3

        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
