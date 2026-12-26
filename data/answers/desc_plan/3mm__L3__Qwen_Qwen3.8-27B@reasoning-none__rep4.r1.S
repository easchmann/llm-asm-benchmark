/* x86-64 Linux, System V, AT&T syntax, GNU assembler */
/* mm3: G = (A*B) * (C*D)
 * A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
 * E: ni x nj (scratch), F: nj x nl (scratch), G: ni x nl (output)
 * All row-major, doubles.
 */

    .text
    .globl mm3
    .type mm3, @function

mm3:
    /* Save all arguments to the stack first to avoid clobbering issues */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    /* Save stack arguments to local memory (offsets from rbp)
       rbp+16 = A, rbp+24 = B, rbp+32 = F, rbp+40 = C, rbp+48 = D, rbp+56 = G */
    /* Also save the register args */
    movq    %rdi, -8(%rbp)   /* ni */
    movq    %rsi, -16(%rbp)  /* nj */
    movq    %rdx, -24(%rbp)  /* nk */
    movq    %rcx, -32(%rbp)  /* nl */
    movq    %r8,  -40(%rbp)  /* nm */
    movq    %r9,  -48(%rbp)  /* E */

    /* Load all values into callee-saved registers for easy access */
    movq    -8(%rbp), %r15     /* r15 = ni */
    movq    -16(%rbp), %r12    /* r12 = nj */
    movq    -24(%rbp), %r13    /* r13 = nk */
    movq    -32(%rbp), %r14    /* r14 = nl */
    movq    -40(%rbp), %r11    /* r11 = nm */
    movq    -48(%rbp), %r8     /* r8 = E (but we'll use r9 for E pointer) */
    movq    -48(%rbp), %r9     /* r9 = E */

    /* Load matrix pointers from stack args */
    movq    16(%rbp), %rax     /* rax = A */
    movq    24(%rbp), %rbx     /* rbx = B */
    movq    32(%rbp), %r10     /* r10 = F */
    movq    40(%rbp), %r11     /* Wait, r11 is nm. Let me use a different reg for C */
    
    /* Let me re-allocate: 
       r15 = ni
       r12 = nj  
       r13 = nk
       r14 = nl
       r11 = nm
       r9  = E
       rax = A
       rbx = B
       r10 = F
       rdi = C (caller-saved, we can use it)
       rsi = D (caller-saved)
       rdx = G (caller-saved)
    */
    
    movq    32(%rbp), %r10     /* r10 = F */
    movq    40(%rbp), %rdi     /* rdi = C */
    movq    48(%rbp), %rsi     /* rsi = D */
    movq    56(%rbp), %rdx     /* rdx = G */

    /* Now we have:
       Sizes: r15=ni, r12=nj, r13=nk, r14=nl, r11=nm
       Pointers: r9=E, rax=A, rbx=B, r10=F, rdi=C, rsi=D, rdx=G
    */

    /* PART 1: E = A * B (ni x nj result) */
    /* For i in 0..ni-1: */
    movq    $0, %rcx           /* i = 0 */
.L_part1_i_loop:
    cmpq    %r15, %rcx
    jge     .L_part1_done

    /* For j in 0..nj-1: */
    movq    $0, %rdi           /* j = 0 */
.L_part1_j_loop:
    cmpq    %r12, %rdi
    jge     .L_part1_i_next

    /* Compute E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j] */
    /* Initialize accumulator */
    vxorpd  %xmm0, %xmm0       /* acc = 0.0 */

    /* k loop */
    movq    $0, %rsi           /* k = 0 */
.L_part1_k_loop:
    cmpq    %r13, %rsi
    jge     .L_part1_k_done

    /* Load A[i, k] = A + (i*nk + k)*8 */
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    salq    $3, %rax
    addq    %rax, %rax         /* Wait, that's wrong. Let me recalculate */
    
    /* Actually: A[i][k] is at A + (i*nk + k)*8 */
    movq    %rcx, %rax         /* i */
    imulq   %r13, %rax         /* i*nk */
    addq    %rsi, %rax         /* i*nk + k */
    salq    $3, %rax           /* byte offset */
    vmovsd  (%rax), %xmm1      /* A[i,k] */

    /* Load B[k, j] = B + (k*nj + j)*8 */
    movq    %rsi, %rax         /* k */
    imulq   %r12, %rax         /* k*nj */
    addq    %rdi, %rax         /* k*nj + j */
    salq    $3, %rax           /* byte offset */
    vmovsd  (%rax), %xmm2      /* B[k,j] */

    /* acc += A[i,k] * B[k,j] */
    vmulpd  %xmm1, %xmm2
    vaddpd  %xmm2, %xmm0

    incq    %rsi
    jmp     .L_part1_k_loop
.L_part1_k_done:

    /* Store E[i,j] = E + (i*nj + j)*8 */
    movq    %rcx, %rax         /* i */
    imulq   %r12, %rax         /* i*nj */
    addq    %rdi, %rax         /* i*nj + j */
    salq    $3, %rax           /* byte offset */
    vstorepd %xmm0, (%rax)     /* Actually, use vmovupd for unaligned */
    vmovupd %xmm0, (%rax)

    incq    %rdi
    jmp     .L_part1_j_loop
.L_part1_i_next:
    incq    %rcx
    jmp     .L_part1_i_loop
.L_part1_done:

    /* PART 2: F = C * D (nj x nl result) */
    /* For j in 0..nj-1: */
    movq    $0, %rcx           /* j = 0 */
.L_part2_j_loop:
    cmpq    %r12, %rcx
    jge     .L_part2_done

    /* For l in 0..nl-1: */
    movq    $0, %rdi           /* l = 0 */
.L_part2_l_loop:
    cmpq    %r14, %rdi
    jge     .L_part2_j_next

    /* Compute F[j,l] = sum_{m=0}^{nm-1} C[j,m] * D[m,l] */
    vxorpd  %xmm0, %xmm0       /* acc = 0.0 */

    /* m loop */
    movq    $0, %rsi           /* m = 0 */
.L_part2_m_loop:
    cmpq    %r11, %rsi
    jge     .L_part2_m_done

    /* Load C[j, m] = C + (j*nm + m)*8 */
    movq    %rcx, %rax         /* j */
    imulq   %r11, %rax         /* j*nm */
    addq    %rsi, %rax         /* j*nm + m */
    salq    $3, %rax           /* byte offset */
    vmovsd  (%rax), %xmm1      /* C[j,m] */

    /* Load D[m, l] = D + (m*nl + l)*8 */
    movq    %rsi, %rax         /* m */
    imulq   %r14, %rax         /* m*nl */
    addq    %rdi, %rax         /* m*nl + l */
    salq    $3, %rax           /* byte offset */
    vmovsd  (%rax), %xmm2      /* D[m,l] */

    /* acc += C[j,m] * D[m,l] */
    vmulpd  %xmm1, %xmm2
    vaddpd  %xmm2, %xmm0

    incq    %rsi
    jmp     .L_part2_m_loop
.L_part2_m_done:

    /* Store F[j,l] = F + (j*nl + l)*8 */
    movq    %rcx, %rax         /* j */
    imulq   %r14, %rax         /* j*nl */
    addq    %rdi, %rax         /* j*nl + l */
    salq    $3, %rax           /* byte offset */
    vmovupd %xmm0, (%rax)

    incq    %rdi
    jmp     .L_part2_l_loop
.L_part2_j_next:
    incq    %rcx
    jmp     .L_part2_j_loop
.L_part2_done:

    /* PART 3: G = E * F (ni x nl result) */
    /* For i in 0..ni-1: */
    movq    $0, %rcx           /* i = 0 */
.L_part3_i_loop:
    cmpq    %r15, %rcx
    jge     .L_part3_done

    /* For l in 0..nl-1: */
    movq    $0, %rdi           /* l = 0 */
.L_part3_l_loop:
    cmpq    %r14, %rdi
    jge     .L_part3_i_next

    /* Compute G[i,l] = sum_{j=0}^{nj-1} E[i,j] * F[j,l] */
    vxorpd  %xmm0, %xmm0       /* acc = 0.0 */

    /* j loop */
    movq    $0, %rsi           /* j = 0 */
.L_part3_j_loop:
    cmpq    %r12, %rsi
    jge     .L_part3_j_done

    /* Load E[i, j] = E + (i*nj + j)*8 */
    movq    %rcx, %rax         /* i */
    imulq   %r12, %rax         /* i*nj */
    addq    %rsi, %rax         /* i*nj + j */
    salq    $3, %rax           /* byte offset */
    vmovsd  (%rax), %xmm1      /* E[i,j] */

    /* Load F[j, l] = F + (j*nl + l)*8 */
    movq    %rsi, %rax         /* j */
    imulq   %r14, %rax         /* j*nl */
    addq    %rdi, %rax         /* j*nl + l */
    salq    $3, %rax           /* byte offset */
    vmovsd  (%rax), %xmm2      /* F[j,l] */

    /* acc += E[i,j] * F[j,l] */
    vmulpd  %xmm1, %xmm2
    vaddpd  %xmm2, %xmm0

    incq    %rsi
    jmp     .L_part3_j_loop
.L_part3_j_done:

    /* Store G[i,l] = G + (i*nl + l)*8 */
    movq    %rcx, %rax         /* i */
    imulq   %r14, %rax         /* i*nl */
    addq    %rdi, %rax         /* i*nl + l */
    salq    $3, %rax           /* byte offset */
    vmovupd %xmm0, (%rax)

    incq    %rdi
    jmp     .L_part3_l_loop
.L_part3_i_next:
    incq    %rcx
    jmp     .L_part3_i_loop
.L_part3_done:

    /* Epilogue */
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
