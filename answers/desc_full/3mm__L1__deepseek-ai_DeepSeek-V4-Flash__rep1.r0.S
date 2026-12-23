/* mm3.S - x86-64 AVX2 implementation of mm3 */
    .text
    .globl mm3
    .type mm3, @function

/* void mm3(
   long ni,      // rdi
   long nj,      // rsi
   long nk,      // rdx
   long nl,      // rcx
   long nm,      // r8
   double *E,    // r9
   const double *A,  // 8(%rsp)
   const double *B,  // 16(%rsp)
   double *F,        // 24(%rsp)
   const double *C,  // 32(%rsp)
   const double *D,  // 40(%rsp)
   double *G)        // 48(%rsp)
*/

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp

    /* Save arguments that are passed on the stack */
    movq    16(%rbp), %r10      /* A */
    movq    24(%rbp), %r11      /* B */
    movq    32(%rbp), %r12      /* F */
    movq    40(%rbp), %r13      /* C */
    movq    48(%rbp), %r14      /* D */
    movq    56(%rbp), %r15      /* G */

    /* Store original loop limits for use later */
    movq    %rdi, -64(%rbp)     /* ni */
    movq    %rsi, -56(%rbp)     /* nj */
    movq    %rdx, -48(%rbp)     /* nk */
    movq    %rcx, -40(%rbp)     /* nl */
    movq    %r8,  -32(%rbp)     /* nm */

    /* -------------------------------------------------
       First pass: compute E = A * B   (ni x nk times nk x nj -> ni x nj)
       E stored row-major, size ni*nj doubles
       ------------------------------------------------- */
    movq    -64(%rbp), %rax     /* ni */
    imulq   -56(%rbp), %rax     /* ni*nj */
    testq   %rax, %rax
    jle     .L_done_first

    /* Zero E */
    xorl    %ecx, %ecx
.L_zero_E:
    movsd   %xmm0, (%r9,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .L_zero_E

    /* Triple loop: i (rdi), j (rsi), k (rdx) */
    xorl    %edi, %edi         /* i = 0 */
.L_outer_i:
    cmpq    -64(%rbp), %rdi
    jge     .L_end_outer_i
    xorl    %esi, %esi         /* j = 0 */
.L_mid_j:
    cmpq    -56(%rbp), %rsi
    jge     .L_next_i
    /* compute dot product for E[i][j] */
    xorl    %edx, %edx         /* k = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator (4 doubles) */
    vxorpd  %ymm1, %ymm1, %ymm1   /* accumulator (second half) */

.L_k_loop_E:
    cmpq    -48(%rbp), %rdx
    jge     .L_reduce_E

    /* A[i][k] location = (i*nk + k)*8 */
    movq    -48(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rdx, %rax
    leaq    (%r10,%rax,8), %rbx   /* &A[i][k] */

    /* B[k][j] location = (k*nj + j)*8 */
    movq    -56(%rbp), %rax
    imulq   %rdx, %rax
    addq    %rsi, %rax
    leaq    (%r11,%rax,8), %rcx   /* &B[k][j] */

    /* Load 4 doubles from A if possible */
    movq    -48(%rbp), %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .L_scalar_E

    vmovupd (%rbx), %ymm2
    vmovupd (%rcx), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    addq    $4, %rdx
    jmp     .L_k_loop_E

.L_scalar_E:
    /* handle leftover scalars */
    vmovsd  (%rbx), %xmm2
    vmovsd  (%rcx), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %rdx
    jmp     .L_k_loop_E

.L_reduce_E:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rdi,8*0)   /* store somehow using index */
    /* compute linear index = i*nj + j */
    movq    -56(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rsi, %rax
    vmovsd  %xmm0, (%r9,%rax,8)
    incq    %rsi
    jmp     .L_mid_j
.L_next_i:
    incq    %rdi
    jmp     .L_outer_i
.L_end_outer_i:
.L_done_first:

    /* -------------------------------------------------
       Second pass: compute F = C * D   (nj x nm times nm x nl -> nj x nl)
       F stored row-major, size nj*nl doubles
       ------------------------------------------------- */
    movq    -56(%rbp), %rax     /* nj */
    imulq   -40(%rbp), %rax     /* nj*nl */
    testq   %rax, %rax
    jle     .L_done_second

    /* Zero F */
    xorl    %ecx, %ecx
.L_zero_F:
    movsd   %xmm0, (%r12,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .L_zero_F

    xorl    %edi, %edi         /* i = 0 (nj) */
.L_F_outer_i:
    cmpq    -56(%rbp), %rdi
    jge     .L_F_end_outer_i
    xorl    %esi, %esi         /* j = 0 (nl) */
.L_F_mid_j:
    cmpq    -40(%rbp), %rsi
    jge     .L_F_next_i
    xorl    %edx, %edx         /* k = 0 (nm) */
    vxorpd  %ymm0, %ymm0, %ymm0
.L_F_k_loop:
    cmpq    -32(%rbp), %rdx
    jge     .L_F_reduce
    /* C[i][k] loc = (i*nm + k)*8 */
    movq    -32(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rdx, %rax
    leaq    (%r13,%rax,8), %rbx
    /* D[k][j] loc = (k*nl + j)*8 */
    movq    -40(%rbp), %rax
    imulq   %rdx, %rax
    addq    %rsi, %rax
    leaq    (%r14,%rax,8), %rcx
    movq    -32(%rbp), %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .L_F_scalar
    vmovupd (%rbx), %ymm2
    vmovupd (%rcx), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    addq    $4, %rdx
    jmp     .L_F_k_loop
.L_F_scalar:
    vmovsd  (%rbx), %xmm2
    vmovsd  (%rcx), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %rdx
    jmp     .L_F_k_loop
.L_F_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    movq    -40(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rsi, %rax
    vmovsd  %xmm0, (%r12,%rax,8)
    incq    %rsi
    jmp     .L_F_mid_j
.L_F_next_i:
    incq    %rdi
    jmp     .L_F_outer_i
.L_F_end_outer_i:
.L_done_second:

    /* -------------------------------------------------
       Third pass: compute G = E * F   (ni x nj times nj x nl -> ni x nl)
       ------------------------------------------------- */
    movq    -64(%rbp), %rax     /* ni */
    imulq   -40(%rbp), %rax     /* ni*nl */
    testq   %rax, %rax
    jle     .L_done_third

    xorl    %edi, %edi         /* i = 0 (ni) */
.L_G_outer_i:
    cmpq    -64(%rbp), %rdi
    jge     .L_G_end_outer_i
    xorl    %esi, %esi         /* j = 0 (nl) */
.L_G_mid_j:
    cmpq    -40(%rbp), %rsi
    jge     .L_G_next_i
    xorl    %edx, %edx         /* k = 0 (nj) */
    vxorpd  %ymm0, %ymm0, %ymm0
.L_G_k_loop:
    cmpq    -56(%rbp), %rdx
    jge     .L_G_reduce
    /* E[i][k] loc = (i*nj + k)*8 */
    movq    -56(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rdx, %rax
    leaq    (%r9,%rax,8), %rbx
    /* F[k][j] loc = (k*nl + j)*8 */
    movq    -40(%rbp), %rax
    imulq   %rdx, %rax
    addq    %rsi, %rax
    leaq    (%r12,%rax,8), %rcx
    movq    -56(%rbp), %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .L_G_scalar
    vmovupd (%rbx), %ymm2
    vmovupd (%rcx), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    addq    $4, %rdx
    jmp     .L_G_k_loop
.L_G_scalar:
    vmovsd  (%rbx), %xmm2
    vmovsd  (%rcx), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %rdx
    jmp     .L_G_k_loop
.L_G_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    movq    -40(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rsi, %rax
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rsi
    jmp     .L_G_mid_j
.L_G_next_i:
    incq    %rdi
    jmp     .L_G_outer_i
.L_G_end_outer_i:
.L_done_third:

    /* restore regs & return */
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
