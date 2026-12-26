    .text
    .globl mm3
    .type mm3, @function

/* mm3:
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   r8  = nm
   r9  = E
   8(%rsp)  = A
   16(%rsp) = B
   24(%rsp) = F
   32(%rsp) = C
   40(%rsp) = D
   48(%rsp) = G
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

    /* Load stack args */
    movq    16(%rbp), %r10      /* A */
    movq    24(%rbp), %r11      /* B */
    movq    32(%rbp), %r12      /* F */
    movq    40(%rbp), %r13      /* C */
    movq    48(%rbp), %r14      /* D */
    movq    56(%rbp), %r15      /* G */

    /* Save loop limits */
    movq    %rdi, -64(%rbp)     /* ni */
    movq    %rsi, -56(%rbp)     /* nj */
    movq    %rdx, -48(%rbp)     /* nk */
    movq    %rcx, -40(%rbp)     /* nl */
    movq    %r8,  -32(%rbp)     /* nm */

    /* ---------- First pass: E = A * B (ni*nk x nk*nj -> ni*nj) ---------- */
    movq    -64(%rbp), %rax
    imulq   -56(%rbp), %rax
    testq   %rax, %rax
    jle     .L_done_first

    /* Zero E */
    xorl    %ecx, %ecx
.L_zero_E:
    vmovsd  %xmm0, (%r9,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .L_zero_E

    xorl    %edi, %edi         /* i = 0 */
.L_outer_i:
    cmpq    -64(%rbp), %rdi
    jge     .L_end_outer_i
    xorl    %esi, %esi         /* j = 0 */
.L_mid_j:
    cmpq    -56(%rbp), %rsi
    jge     .L_next_i
    xorl    %edx, %edx         /* k = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator */
    vxorpd  %ymm1, %ymm1, %ymm1   /* second accumulator (unused) */
.L_k_loop_E:
    cmpq    -48(%rbp), %rdx
    jge     .L_reduce_E

    /* A[i][k] */
    movq    -48(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rdx, %rax
    leaq    (%r10,%rax,8), %rbx

    /* B[k][j] */
    movq    -56(%rbp), %rax
    imulq   %rdx, %rax
    addq    %rsi, %rax
    leaq    (%r11,%rax,8), %rcx

    /* Check if at least 4 elements remain in this row */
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
    vmovsd  (%rbx), %xmm2
    vmovsd  (%rcx), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %rdx
    jmp     .L_k_loop_E

.L_reduce_E:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* linear index = i*nj + j */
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

    /* ---------- Second pass: F = C * D (nj*nm x nm*nl -> nj*nl) ---------- */
    movq    -56(%rbp), %rax
    imulq   -40(%rbp), %rax
    testq   %rax, %rax
    jle     .L_done_second

    xorl    %ecx, %ecx
.L_zero_F:
    vmovsd  %xmm0, (%r12,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .L_zero_F

    xorl    %edi, %edi         /* i = 0 */
.L_F_outer_i:
    cmpq    -56(%rbp), %rdi
    jge     .L_F_end_outer_i
    xorl    %esi, %esi         /* j = 0 */
.L_F_mid_j:
    cmpq    -40(%rbp), %rsi
    jge     .L_F_next_i
    xorl    %edx, %edx         /* k = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.L_F_k_loop:
    cmpq    -32(%rbp), %rdx
    jge     .L_F_reduce

    /* C[i][k] */
    movq    -32(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rdx, %rax
    leaq    (%r13,%rax,8), %rbx

    /* D[k][j] */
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

    /* ---------- Third pass: G = E * F (ni*nj x nj*nl -> ni*nl) ---------- */
    movq    -64(%rbp), %rax
    imulq   -40(%rbp), %rax
    testq   %rax, %rax
    jle     .L_done_third

    xorl    %edi, %edi         /* i = 0 */
.L_G_outer_i:
    cmpq    -64(%rbp), %rdi
    jge     .L_G_end_outer_i
    xorl    %esi, %esi         /* j = 0 */
.L_G_mid_j:
    cmpq    -40(%rbp), %rsi
    jge     .L_G_next_i
    xorl    %edx, %edx         /* k = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.L_G_k_loop:
    cmpq    -56(%rbp), %rdx
    jge     .L_G_reduce

    /* E[i][k] */
    movq    -56(%rbp), %rax
    imulq   %rdi, %rax
    addq    %rdx, %rax
    leaq    (%r9,%rax,8), %rbx

    /* F[k][j] */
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

    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
