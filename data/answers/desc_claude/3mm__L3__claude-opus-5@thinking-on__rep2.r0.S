/* mm3: G = (A*B) * (C*D)   -- call-id: 603702
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *   stack: A, B, F, C, D, G
 *
 *   E = A*B   (ni x nj)  A: ni x nk, B: nk x nj
 *   F = C*D   (nj x nl)  C: nj x nm, D: nm x nl
 *   G = E*F   (ni x nl)
 *
 * SSE2/AVX/AVX2 only (no AVX-512, no FMA, no external calls).
 */

    .text

/* ---- kernel parameter slots (rsp relative, inside mm3's frame) ---- */
    .equ P_M,    64          /* rows of dest / rows of Amat        */
    .equ P_N,    72          /* cols of dest == cols of Bmat       */
    .equ P_K,    80          /* cols of Amat == rows of Bmat       */
    .equ P_A,    88          /* Amat pointer (row stride K)        */
    .equ P_B,    96          /* Bmat pointer (row stride N)        */
    .equ P_C,   104          /* dest  pointer (row stride N)       */
    .equ P_LDA, 112          /* K*8                                */
    .equ P_LDB, 120          /* N*8                                */

/* =====================================================================
 * MATMUL : dest[M x N] = Amat[M x K] * Bmat[K x N]
 *
 * register use inside the kernel:
 *   r8  = rows remaining        r9  = Amat row pointer
 *   r10 = dest row pointer      r11 = K
 *   r12 = N                     r13 = lda8 (K*8)
 *   r14 = ldb8 (N*8)            r15 = Bmat base
 *   rbp = 3*lda8
 *   rbx = cols remaining        rcx = byte offset in row
 *   rax,rdx,rsi,rdi = scratch
 * ===================================================================== */
.macro MATMUL
    movq    P_K(%rsp), %rax
    shlq    $3, %rax
    movq    %rax, P_LDA(%rsp)
    movq    P_N(%rsp), %rax
    shlq    $3, %rax
    movq    %rax, P_LDB(%rsp)

    movq    P_M(%rsp),   %r8
    movq    P_A(%rsp),   %r9
    movq    P_C(%rsp),   %r10
    movq    P_K(%rsp),   %r11
    movq    P_N(%rsp),   %r12
    movq    P_LDA(%rsp), %r13
    movq    P_LDB(%rsp), %r14
    movq    P_B(%rsp),   %r15
    leaq    (%r13,%r13,2), %rbp          /* 3*lda8 */

/* ---------------- blocks of 4 rows ---------------- */
.Lblk4_\@:
    cmpq    $4, %r8
    jl      .Lrows_\@
    movq    %r12, %rbx
    xorl    %ecx, %ecx

/* ---- 4 rows x 8 cols ---- */
.Lj8_\@:
    cmpq    $8, %rbx
    jl      .Lj4_\@
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    movq    %r11, %rdx
    movq    %r9,  %rdi
    leaq    (%r15,%rcx), %rsi
.Lk8_\@:
    vmovupd (%rsi), %ymm8
    vmovupd 32(%rsi), %ymm9
    vbroadcastsd (%rdi), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm0,  %ymm0
    vmulpd  %ymm9,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm1,  %ymm1
    vbroadcastsd (%rdi,%r13), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm2,  %ymm2
    vmulpd  %ymm9,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm3,  %ymm3
    vbroadcastsd (%rdi,%r13,2), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm4,  %ymm4
    vmulpd  %ymm9,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm5,  %ymm5
    vbroadcastsd (%rdi,%rbp), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6,  %ymm6
    vmulpd  %ymm9,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm7,  %ymm7
    addq    $8, %rdi
    addq    %r14, %rsi
    decq    %rdx
    jnz     .Lk8_\@
    leaq    (%r10,%rcx), %rax
    leaq    (%rax,%r14,2), %rdx
    addq    %r14, %rdx
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, (%rax,%r14)
    vmovupd %ymm3, 32(%rax,%r14)
    vmovupd %ymm4, (%rax,%r14,2)
    vmovupd %ymm5, 32(%rax,%r14,2)
    vmovupd %ymm6, (%rdx)
    vmovupd %ymm7, 32(%rdx)
    addq    $64, %rcx
    subq    $8, %rbx
    jmp     .Lj8_\@

/* ---- 4 rows x 4 cols ---- */
.Lj4_\@:
    cmpq    $4, %rbx
    jl      .Lj1_\@
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm6, %xmm6, %xmm6
    movq    %r11, %rdx
    movq    %r9,  %rdi
    leaq    (%r15,%rcx), %rsi
.Lk4_\@:
    vmovupd (%rsi), %ymm8
    vbroadcastsd (%rdi), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm0,  %ymm0
    vbroadcastsd (%rdi,%r13), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm2,  %ymm2
    vbroadcastsd (%rdi,%r13,2), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm4,  %ymm4
    vbroadcastsd (%rdi,%rbp), %ymm10
    vmulpd  %ymm8,  %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6,  %ymm6
    addq    $8, %rdi
    addq    %r14, %rsi
    decq    %rdx
    jnz     .Lk4_\@
    leaq    (%r10,%rcx), %rax
    leaq    (%rax,%r14,2), %rdx
    addq    %r14, %rdx
    vmovupd %ymm0, (%rax)
    vmovupd %ymm2, (%rax,%r14)
    vmovupd %ymm4, (%rax,%r14,2)
    vmovupd %ymm6, (%rdx)
    addq    $32, %rcx
    subq    $4, %rbx
    jmp     .Lj4_\@

/* ---- 4 rows x 1 col ---- */
.Lj1_\@:
    testq   %rbx, %rbx
    jle     .Ljdone_\@
.Lj1l_\@:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm6, %xmm6, %xmm6
    movq    %r11, %rdx
    movq    %r9,  %rdi
    leaq    (%r15,%rcx), %rsi
.Lk1_\@:
    vmovsd  (%rsi), %xmm8
    vmovsd  (%rdi), %xmm10
    vmulsd  %xmm8,  %xmm10, %xmm11
    vaddsd  %xmm11, %xmm0,  %xmm0
    vmovsd  (%rdi,%r13), %xmm10
    vmulsd  %xmm8,  %xmm10, %xmm11
    vaddsd  %xmm11, %xmm2,  %xmm2
    vmovsd  (%rdi,%r13,2), %xmm10
    vmulsd  %xmm8,  %xmm10, %xmm11
    vaddsd  %xmm11, %xmm4,  %xmm4
    vmovsd  (%rdi,%rbp), %xmm10
    vmulsd  %xmm8,  %xmm10, %xmm11
    vaddsd  %xmm11, %xmm6,  %xmm6
    addq    $8, %rdi
    addq    %r14, %rsi
    decq    %rdx
    jnz     .Lk1_\@
    leaq    (%r10,%rcx), %rax
    leaq    (%rax,%r14,2), %rdx
    addq    %r14, %rdx
    vmovsd  %xmm0, (%rax)
    vmovsd  %xmm2, (%rax,%r14)
    vmovsd  %xmm4, (%rax,%r14,2)
    vmovsd  %xmm6, (%rdx)
    addq    $8, %rcx
    decq    %rbx
    jnz     .Lj1l_\@
.Ljdone_\@:
    leaq    (%r9,%r13,4),  %r9
    leaq    (%r10,%r14,4), %r10
    subq    $4, %r8
    jmp     .Lblk4_\@

/* ---------------- leftover rows, one at a time ---------------- */
.Lrows_\@:
    testq   %r8, %r8
    jle     .Ldone_\@
.Lrow_\@:
    movq    %r12, %rbx
    xorl    %ecx, %ecx

.Lr16_\@:
    cmpq    $16, %rbx
    jl      .Lr4_\@
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    movq    %r11, %rdx
    movq    %r9,  %rdi
    leaq    (%r15,%rcx), %rsi
.Lrk16_\@:
    vbroadcastsd (%rdi), %ymm10
    vmulpd  (%rsi),   %ymm10, %ymm11
    vaddpd  %ymm11,   %ymm0,  %ymm0
    vmulpd  32(%rsi), %ymm10, %ymm11
    vaddpd  %ymm11,   %ymm1,  %ymm1
    vmulpd  64(%rsi), %ymm10, %ymm11
    vaddpd  %ymm11,   %ymm2,  %ymm2
    vmulpd  96(%rsi), %ymm10, %ymm11
    vaddpd  %ymm11,   %ymm3,  %ymm3
    addq    $8, %rdi
    addq    %r14, %rsi
    decq    %rdx
    jnz     .Lrk16_\@
    leaq    (%r10,%rcx), %rax
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    addq    $128, %rcx
    subq    $16, %rbx
    jmp     .Lr16_\@

.Lr4_\@:
    cmpq    $4, %rbx
    jl      .Lr1_\@
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %rdx
    movq    %r9,  %rdi
    leaq    (%r15,%rcx), %rsi
.Lrk4_\@:
    vbroadcastsd (%rdi), %ymm10
    vmulpd  (%rsi), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm0,  %ymm0
    addq    $8, %rdi
    addq    %r14, %rsi
    decq    %rdx
    jnz     .Lrk4_\@
    leaq    (%r10,%rcx), %rax
    vmovupd %ymm0, (%rax)
    addq    $32, %rcx
    subq    $4, %rbx
    jmp     .Lr4_\@

.Lr1_\@:
    testq   %rbx, %rbx
    jle     .Lrowdone_\@
.Lr1l_\@:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %rdx
    movq    %r9,  %rdi
    leaq    (%r15,%rcx), %rsi
.Lrk1_\@:
    vmovsd  (%rdi), %xmm10
    vmulsd  (%rsi), %xmm10, %xmm11
    vaddsd  %xmm11, %xmm0,  %xmm0
    addq    $8, %rdi
    addq    %r14, %rsi
    decq    %rdx
    jnz     .Lrk1_\@
    leaq    (%r10,%rcx), %rax
    vmovsd  %xmm0, (%rax)
    addq    $8, %rcx
    decq    %rbx
    jnz     .Lr1l_\@

.Lrowdone_\@:
    addq    %r13, %r9
    addq    %r14, %r10
    decq    %r8
    jnz     .Lrow_\@
.Ldone_\@:
.endm

/* ===================================================================== */
    .globl  mm3
    .type   mm3, @function
    .align  16
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp
    /* incoming stack args (entry rsp + 8 .. +48) are now at 184..224 */

    movq    %rdi, 0(%rsp)            /* ni */
    movq    %rsi, 8(%rsp)            /* nj */
    movq    %rdx, 16(%rsp)           /* nk */
    movq    %rcx, 24(%rsp)           /* nl */
    movq    %r8,  32(%rsp)           /* nm */
    movq    %r9,  40(%rsp)           /* E  */
    movq    200(%rsp), %rax          /* F  */
    movq    %rax, 48(%rsp)
    movq    224(%rsp), %rax          /* G  */
    movq    %rax, 56(%rsp)

    /* ---------- E = A * B : (ni x nj) = (ni x nk)*(nk x nj) ---------- */
    movq    %rdi, P_M(%rsp)
    movq    %rsi, P_N(%rsp)
    movq    %rdx, P_K(%rsp)
    movq    184(%rsp), %rax          /* A */
    movq    %rax, P_A(%rsp)
    movq    192(%rsp), %rax          /* B */
    movq    %rax, P_B(%rsp)
    movq    %r9,  P_C(%rsp)          /* E */
    MATMUL

    /* ---------- F = C * D : (nj x nl) = (nj x nm)*(nm x nl) ---------- */
    movq    8(%rsp),  %rax
    movq    %rax, P_M(%rsp)          /* nj */
    movq    24(%rsp), %rax
    movq    %rax, P_N(%rsp)          /* nl */
    movq    32(%rsp), %rax
    movq    %rax, P_K(%rsp)          /* nm */
    movq    208(%rsp), %rax          /* C */
    movq    %rax, P_A(%rsp)
    movq    216(%rsp), %rax          /* D */
    movq    %rax, P_B(%rsp)
    movq    48(%rsp),  %rax          /* F */
    movq    %rax, P_C(%rsp)
    MATMUL

    /* ---------- G = E * F : (ni x nl) = (ni x nj)*(nj x nl) ---------- */
    movq    0(%rsp),  %rax
    movq    %rax, P_M(%rsp)          /* ni */
    movq    24(%rsp), %rax
    movq    %rax, P_N(%rsp)          /* nl */
    movq    8(%rsp),  %rax
    movq    %rax, P_K(%rsp)          /* nj */
    movq    40(%rsp), %rax           /* E */
    movq    %rax, P_A(%rsp)
    movq    48(%rsp), %rax           /* F */
    movq    %rax, P_B(%rsp)
    movq    56(%rsp), %rax           /* G */
    movq    %rax, P_C(%rsp)
    MATMUL

    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
