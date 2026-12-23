    .text
    .globl  mm3
    .type   mm3, @function

/* ============================================================
   Generic row-major matmul, expanded inline (no calls):
       Cout[M x N] = Ain[M x K] * Bin[K x N]

   Inputs (all clobbered):
       %rdi = Cout   %rsi = Ain   %rdx = Bin
       %r10 = M      %r11 = N     %rbx = K
   Clobbers: rax, rcx, r8, r9, r12, r13, r14, r15, ymm0-ymm5

   Per output row i:
       zero Cout[i][0..N-1]
       for k: Cout[i][:] += Ain[i][k] * Bin[k][:]      (AXPY)
   Row-major streaming on both source and destination.
   ============================================================ */
    .macro  MATMUL
    testq   %r10, %r10
    jle     9f
    testq   %r11, %r11
    jle     9f

    movq    %r11, %r14
    shlq    $3, %r14            /* r14 = N*8 : Bin / Cout row stride */
    movq    %rbx, %r15
    shlq    $3, %r15            /* r15 = K*8 : Ain row stride */

1:  /* ================= row loop (M iterations) ================= */

    /* ---- zero the destination row ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rax
    movq    %r11, %rcx
    cmpq    $16, %rcx
    jl      3f
2:  vmovupd %ymm0,   0(%rax)
    vmovupd %ymm0,  32(%rax)
    vmovupd %ymm0,  64(%rax)
    vmovupd %ymm0,  96(%rax)
    addq    $128, %rax
    subq    $16, %rcx
    cmpq    $16, %rcx
    jge     2b
3:  cmpq    $4, %rcx
    jl      5f
4:  vmovupd %ymm0, 0(%rax)
    addq    $32, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     4b
5:  testq   %rcx, %rcx
    jle     7f
6:  vmovsd  %xmm0, 0(%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     6b
7:

    /* ---- K AXPY updates into this row ---- */
    testq   %rbx, %rbx
    jle     8f
    movq    %rsi, %r12          /* &Ain[i][0] */
    movq    %rdx, %r13          /* &Bin[0][0] */
    movq    %rbx, %r8           /* k counter  */

10: vbroadcastsd 0(%r12), %ymm1
    movq    %rdi, %rax          /* dst ptr */
    movq    %r13, %rcx          /* src ptr */
    movq    %r11, %r9           /* n remaining */

    cmpq    $16, %r9
    jl      12f
11: vmovupd   0(%rcx), %ymm2
    vmovupd  32(%rcx), %ymm3
    vmovupd  64(%rcx), %ymm4
    vmovupd  96(%rcx), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd    0(%rax), %ymm2, %ymm2
    vaddpd   32(%rax), %ymm3, %ymm3
    vaddpd   64(%rax), %ymm4, %ymm4
    vaddpd   96(%rax), %ymm5, %ymm5
    vmovupd %ymm2,   0(%rax)
    vmovupd %ymm3,  32(%rax)
    vmovupd %ymm4,  64(%rax)
    vmovupd %ymm5,  96(%rax)
    addq    $128, %rcx
    addq    $128, %rax
    subq    $16, %r9
    cmpq    $16, %r9
    jge     11b

12: cmpq    $4, %r9
    jl      14f
13: vmovupd 0(%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  0(%rax), %ymm2, %ymm2
    vmovupd %ymm2, 0(%rax)
    addq    $32, %rcx
    addq    $32, %rax
    subq    $4, %r9
    cmpq    $4, %r9
    jge     13b

14: testq   %r9, %r9
    jle     16f
15: vmovsd  0(%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  0(%rax), %xmm2, %xmm2
    vmovsd  %xmm2, 0(%rax)
    addq    $8, %rcx
    addq    $8, %rax
    decq    %r9
    jnz     15b

16: addq    $8,   %r12          /* next Ain element in row i */
    addq    %r14, %r13          /* next Bin row             */
    decq    %r8
    jnz     10b

8:  addq    %r14, %rdi          /* Cout: next row */
    addq    %r15, %rsi          /* Ain : next row */
    decq    %r10
    jnz     1b

9:
    .endm

/* ============================================================
   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G)

   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
   16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G

   Frame scratch (rbp-relative):
     -48 ni   -56 nj   -64 nk   -72 nl   -80 nm   -88 E   -96 G
   ============================================================ */
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                /* -8  */
    pushq   %r12                /* -16 */
    pushq   %r13                /* -24 */
    pushq   %r14                /* -32 */
    pushq   %r15                /* -40 */
    subq    $56, %rsp           /* scratch; 8+48+56 = 112, 16B aligned */

    movq    %rdi, -48(%rbp)     /* ni */
    movq    %rsi, -56(%rbp)     /* nj */
    movq    %rdx, -64(%rbp)     /* nk */
    movq    %rcx, -72(%rbp)     /* nl */
    movq    %r8,  -80(%rbp)     /* nm */
    movq    %r9,  -88(%rbp)     /* E  */
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)     /* G  */

    /* ---- pass 1: E[ni x nj] = A[ni x nk] * B[nk x nj] ---- */
    movq    -88(%rbp), %rdi
    movq    16(%rbp),  %rsi
    movq    24(%rbp),  %rdx
    movq    -48(%rbp), %r10
    movq    -56(%rbp), %r11
    movq    -64(%rbp), %rbx
    MATMUL

    /* ---- pass 2: F[nj x nl] = C[nj x nm] * D[nm x nl] ---- */
    movq    32(%rbp),  %rdi
    movq    40(%rbp),  %rsi
    movq    48(%rbp),  %rdx
    movq    -56(%rbp), %r10
    movq    -72(%rbp), %r11
    movq    -80(%rbp), %rbx
    MATMUL

    /* ---- pass 3: G[ni x nl] = E[ni x nj] * F[nj x nl] ---- */
    movq    -96(%rbp), %rdi
    movq    -88(%rbp), %rsi
    movq    32(%rbp),  %rdx
    movq    -48(%rbp), %r10
    movq    -72(%rbp), %r11
    movq    -56(%rbp), %rbx
    MATMUL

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
