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
     16(%rsp) = A      (after push of 6 regs -> adjusted below)
     24(%rsp) = B
     32(%rsp) = F
     40(%rsp) = C
     48(%rsp) = D
     56(%rsp) = G
   ------------------------------------------------------------------ */

/* GEMM macro: C(m x n) = A(m x k) * B(k x n), row-major, C overwritten */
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
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stash all arguments in a local frame so the macro can clobber
       everything freely.  Frame layout (relative to %rbp - 112):
          -8(%rbp)  : ni
         -16(%rbp)  : nj
         -24(%rbp)  : nk
         -32(%rbp)  : nl
         -40(%rbp)  : nm
         -48(%rbp)  : E
         -56(%rbp)  : A
         -64(%rbp)  : B
         -72(%rbp)  : F
         -80(%rbp)  : C
         -88(%rbp)  : D
         -96(%rbp)  : G
       (The 5 pushes above already moved %rsp; reserve extra room.) */
    subq    $128, %rsp

    movq    %rdi, -8(%rbp)              /* ni */
    movq    %rsi, -16(%rbp)             /* nj */
    movq    %rdx, -24(%rbp)             /* nk */
    movq    %rcx, -32(%rbp)             /* nl */
    movq    %r8,  -40(%rbp)             /* nm */
    movq    %r9,  -48(%rbp)             /* E  */

    movq    16(%rbp), %rax              /* A  */
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax              /* B  */
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax              /* F  */
    movq    %rax, -72(%rbp)
    movq    40(%rbp), %rax              /* C  */
    movq    %rax, -80(%rbp)
    movq    48(%rbp), %rax              /* D  */
    movq    %rax, -88(%rbp)
    movq    56(%rbp), %rax              /* G  */
    movq    %rax, -96(%rbp)

    /* ---- E (ni x nj) = A (ni x nk) * B (nk x nj) ---- */
    GEMM -48(%rbp), -56(%rbp), -64(%rbp), -8(%rbp), -24(%rbp), -16(%rbp), _e

    /* ---- F (nj x nl) = C (nj x nm) * D (nm x nl) ---- */
    GEMM -72(%rbp), -80(%rbp), -88(%rbp), -16(%rbp), -40(%rbp), -32(%rbp), _f

    /* ---- G (ni x nl) = E (ni x nj) * F (nj x nl) ---- */
    GEMM -96(%rbp), -48(%rbp), -72(%rbp), -8(%rbp), -16(%rbp), -32(%rbp), _g

    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
