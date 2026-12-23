/* mm3: optimized matrix multiply with scratch spaces E and F */
.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          /* alignment */

    /* Arguments: 
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       r8  = nm
       r9  = E
       8(%rbp) = A
       16(%rbp)= B
       24(%rbp)= F
       32(%rbp)= C
       40(%rbp)= D
       48(%rbp)= G
    */

    movq  %rdi, %r13        /* ni */
    movq  %rsi, %r14        /* nj */
    movq  %rdx, %r15        /* nk */
    movq  %rcx, %r12        /* nl */
    movq  %r8,  %rbx        /* nm */
    movq  %r9,  %rdi        /* E */
    movq  8(%rbp), %rsi     /* A */
    movq  16(%rbp), %rdx    /* B */
    movq  24(%rbp), %rcx    /* F */
    movq  32(%rbp), %r8     /* C */
    movq  40(%rbp), %r9     /* D */
    movq  48(%rbp), %r10    /* G */

    /* ---- Step 1: E = A * B,  dimensions ni x nj ---- */
    /* for i in 0..ni-1 */
    xorq  %r11, %r11        /* i = 0 */
.L_E_i_loop:
    cmpq  %r13, %r11
    jge   .L_E_done
    /* for j in 0..nj-1 */
    xorq  %rax, %rax        /* j = 0 */
.L_E_j_loop:
    cmpq  %r14, %rax
    jge   .L_E_j_done
    vxorpd %ymm0, %ymm0, %ymm0 /* acc = 0 */
    /* for k in 0..nk-1, accumulate 4 doubles at a time */
    xorq  %r9, %r9          /* k = 0 */
.L_E_k_loop:
    cmpq  %r15, %r9
    jge   .L_E_k_done
    /* A[i][k] = *(A + i*nk + k) */
    movq  %rsi, %rcx
    imulq %r15, %r11        /* temp = i*nk */ 
    addq  %r9, %rcx
    addq  %r11, %rcx
    vmovupd (%rcx), %ymm1   /* load A[i][k..k+3] */
    /* B[k][j] = *(B + k*nj + j) */
    movq  %rdx, %rcx
    imulq %r14, %r9         /* temp = k*nj */
    addq  %rax, %rcx
    addq  %r9,  %rcx
    vmovupd (%rcx), %ymm2   /* load B[k][j..j+3] */
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq  $4, %r9
    jmp   .L_E_k_loop
.L_E_k_done:
    /* horizontal sum of ymm0 */
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    /* store low 64-bit into E */
    movq  %rdi, %rcx
    imulq %r14, %r11        /* i*nj */
    addq  %rax, %rcx
    addq  %r11, %rcx
    vmovsd %xmm0, (%rcx)
    incq  %rax
    jmp   .L_E_j_loop
.L_E_j_done:
    incq  %r11
    jmp   .L_E_i_loop
.L_E_done:

    /* ---- Step 2: F = C * D, dimensions nj x nl ---- */
    /* for i in 0..nj-1 */
    xorq  %r11, %r11        /* i = 0 */
.L_F_i_loop:
    cmpq  %r14, %r11
    jge   .L_F_done
    /* for j in 0..nl-1 */
    xorq  %rax, %rax
.L_F_j_loop:
    cmpq  %r12, %rax
    jge   .L_F_j_done
    vxorpd %ymm0, %ymm0, %ymm0
    /* for k in 0..nm-1 */
    xorq  %r9, %r9
.L_F_k_loop:
    cmpq  %rbx, %r9
    jge   .L_F_k_done
    /* C[i][k] = *(C + i*nm + k) */
    movq  %r8, %rcx
    imulq %rbx, %r11
    addq  %r9, %rcx
    addq  %r11, %rcx
    vmovupd (%rcx), %ymm1
    /* D[k][j] = *(D + k*nl + j) */
    movq  %r9, %rcx
    imulq %r12, %rcx
    addq  %rax, %rcx
    addq  %r9, %rcx
    vmovupd (%rcx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq  $4, %r9
    jmp   .L_F_k_loop
.L_F_k_done:
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    /* store to F */
    movq  %rcx, %rdx
    imulq %r12, %r11
    addq  %rax, %rdx
    addq  %r11, %rdx
    vmovsd %xmm0, (%rdx)
    incq  %rax
    jmp   .L_F_j_loop
.L_F_j_done:
    incq  %r11
    jmp   .L_F_i_loop
.L_F_done:

    /* ---- Step 3: G = E * F, dimensions ni x nl ---- */
    /* for i in 0..ni-1 */
    xorq  %r11, %r11
.L_G_i_loop:
    cmpq  %r13, %r11
    jge   .L_G_done
    /* for j in 0..nl-1 */
    xorq  %rax, %rax
.L_G_j_loop:
    cmpq  %r12, %rax
    jge   .L_G_j_done
    vxorpd %ymm0, %ymm0, %ymm0
    /* for k in 0..nj-1 */
    xorq  %r9, %r9
.L_G_k_loop:
    cmpq  %r14, %r9
    jge   .L_G_k_done
    /* E[i][k] = *(E + i*nj + k) */
    movq  %rdi, %rcx
    imulq %r14, %r11
    addq  %r9, %rcx
    addq  %r11, %rcx
    vmovupd (%rcx), %ymm1
    /* F[k][j] = *(F + k*nl + j) */
    movq  24(%rbp), %rdx
    imulq %r12, %r9
    addq  %rax, %rdx
    addq  %r9, %rdx
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq  $4, %r9
    jmp   .L_G_k_loop
.L_G_k_done:
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    /* store to G */
    movq  %r10, %rcx
    imulq %r12, %r11
    addq  %rax, %rcx
    addq  %r11, %rcx
    vmovsd %xmm0, (%rcx)
    incq  %rax
    jmp   .L_G_j_loop
.L_G_j_done:
    incq  %r11
    jmp   .L_G_i_loop
.L_G_done:

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm3, .-mm3
