    .text
    .globl  mm3
    .type   mm3, @function

/* ------------------------------------------------------------------
   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G)

   Register / stack mapping on entry (System V AMD64):
     rdi = ni
     rsi = nj
     rdx = nk
     rcx = nl
     r8  = nm
     r9  = E
     after "pushq %rbp; movq %rsp,%rbp":
       16(%rbp) = A
       24(%rbp) = B
       32(%rbp) = F
       40(%rbp) = C
       48(%rbp) = D
       56(%rbp) = G

   Frame layout (all below the saved callee-saved registers):
      -8(%rbp)  : saved %rbx
     -16(%rbp)  : saved %r12
     -24(%rbp)  : saved %r13
     -32(%rbp)  : saved %r14
     -40(%rbp)  : saved %r15
     -56(%rbp)  : ni
     -64(%rbp)  : nj
     -72(%rbp)  : nk
     -80(%rbp)  : nl
     -88(%rbp)  : nm
     -96(%rbp)  : E
    -104(%rbp)  : A
    -112(%rbp)  : B
    -120(%rbp)  : F
    -128(%rbp)  : C
    -136(%rbp)  : D
    -144(%rbp)  : G
   ------------------------------------------------------------------ */

/* GEMM macro: C(m x n) = A(m x k) * B(k x n), row-major, C overwritten.
   Clobbers rax,rbx,rcx,rdx,rsi,rdi,r8-r15 and ymm0-ymm5.  %rbp untouched. */
.macro GEMM pC, pA, pB, Mm, Kk, Nn, sfx
    movq    \pC, %r8
    movq    \pA, %r9
    movq    \pB, %r10
    movq    \Mm, %r11
    movq    \Kk, %r12
    movq    \Nn, %r13

    testq   %r11, %r11
    jle     .Li_done\sfx
    testq   %r13, %r13
    jle     .Li_done\sfx

    xorq    %r14, %r14                  /* i = 0 */
.Li_loop\sfx:
    cmpq    %r11, %r14
    jge     .Li_done\sfx

    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rdi          /* &C[i*n] */
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r9,%rax,8), %rsi          /* &A[i*k] */

    /* zero the output row */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx
    movq    %r13, %rdx
    andq    $-4, %rdx
.Lzero4\sfx:
    cmpq    %rdx, %rcx
    jge     .Lzero1\sfx
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lzero4\sfx
.Lzero1\sfx:
    cmpq    %r13, %rcx
    jge     .Lzero_done\sfx
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lzero1\sfx
.Lzero_done\sfx:

    /* accumulate over k */
    xorq    %rbx, %rbx
    movq    %r10, %r15                  /* &B[0*n] */
    testq   %r12, %r12
    jle     .Lk_done\sfx
.Lk_loop\sfx:
    vbroadcastsd (%rsi,%rbx,8), %ymm1

    xorq    %rcx, %rcx
    movq    %r13, %rdx
    andq    $-16, %rdx
    jmp     .Lj16test\sfx
.Lj16\sfx:
    vmovupd (%r15,%rcx,8),   %ymm2
    vmovupd 32(%r15,%rcx,8), %ymm3
    vmovupd 64(%r15,%rcx,8), %ymm4
    vmovupd 96(%r15,%rcx,8), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd  (%rdi,%rcx,8),   %ymm2, %ymm2
    vaddpd  32(%rdi,%rcx,8), %ymm3, %ymm3
    vaddpd  64(%rdi,%rcx,8), %ymm4, %ymm4
    vaddpd  96(%rdi,%rcx,8), %ymm5, %ymm5
    vmovupd %ymm2, (%rdi,%rcx,8)
    vmovupd %ymm3, 32(%rdi,%rcx,8)
    vmovupd %ymm4, 64(%rdi,%rcx,8)
    vmovupd %ymm5, 96(%rdi,%rcx,8)
    addq    $16, %rcx
.Lj16test\sfx:
    cmpq    %rdx, %rcx
    jl      .Lj16\sfx

    movq    %r13, %rdx
    andq    $-4, %rdx
    jmp     .Lj4test\sfx
.Lj4\sfx:
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdi,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    addq    $4, %rcx
.Lj4test\sfx:
    cmpq    %rdx, %rcx
    jl      .Lj4\sfx

    jmp     .Lj1test\sfx
.Lj1\sfx:
    vmovsd  (%r15,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    incq    %rcx
.Lj1test\sfx:
    cmpq    %r13, %rcx
    jl      .Lj1\sfx

    leaq    (%r15,%r13,8), %r15
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lk_loop\sfx
.Lk_done\sfx:

    incq    %r14
    jmp     .Li_loop\sfx
.Li_done\sfx:
.endm


mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $160, %rsp

    /* save callee-saved registers into the reserved frame */
    movq    %rbx, -8(%rbp)
    movq    %r12, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r14, -32(%rbp)
    movq    %r15, -40(%rbp)

    /* stash all arguments below the saved registers */
    movq    %rdi, -56(%rbp)             /* ni */
    movq    %rsi, -64(%rbp)             /* nj */
    movq    %rdx, -72(%rbp)             /* nk */
    movq    %rcx, -80(%rbp)             /* nl */
    movq    %r8,  -88(%rbp)             /* nm */
    movq    %r9,  -96(%rbp)             /* E  */

    movq    16(%rbp), %rax              /* A  */
    movq    %rax, -104(%rbp)
    movq    24(%rbp), %rax              /* B  */
    movq    %rax, -112(%rbp)
    movq    32(%rbp), %rax              /* F  */
    movq    %rax, -120(%rbp)
    movq    40(%rbp), %rax              /* C  */
    movq    %rax, -128(%rbp)
    movq    48(%rbp), %rax              /* D  */
    movq    %rax, -136(%rbp)
    movq    56(%rbp), %rax              /* G  */
    movq    %rax, -144(%rbp)

    /* ---- E (ni x nj) = A (ni x nk) * B (nk x nj) ---- */
    GEMM -96(%rbp), -104(%rbp), -112(%rbp), -56(%rbp), -72(%rbp), -64(%rbp), _e

    /* ---- F (nj x nl) = C (nj x nm) * D (nm x nl) ---- */
    GEMM -120(%rbp), -128(%rbp), -136(%rbp), -64(%rbp), -88(%rbp), -80(%rbp), _f

    /* ---- G (ni x nl) = E (ni x nj) * F (nj x nl) ---- */
    GEMM -144(%rbp), -96(%rbp), -120(%rbp), -56(%rbp), -64(%rbp), -80(%rbp), _g

    vzeroupper

    movq    -8(%rbp),  %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15

    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
