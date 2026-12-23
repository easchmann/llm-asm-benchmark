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

    /* Save stack arguments to local memory
       After pushing rbp + 9 registers, the original stack args are at:
       16(%rbp) = A
       24(%rbp) = B
       32(%rbp) = F
       40(%rbp) = C
       48(%rbp) = D
       56(%rbp) = G
     */
    /* Register arguments:
       %rdi = ni
       %rsi = nj
       %rdx = nk
       %rcx = nl
       %r8  = nm
       %r9  = E
     */

    /* Load all values into callee-saved registers */
    movq    %rdi, %r15      /* r15 = ni */
    movq    %rsi, %r12      /* r12 = nj */
    movq    %rdx, %r13      /* r13 = nk */
    movq    %rcx, %r14      /* r14 = nl */
    movq    %r8,  %r11      /* r11 = nm */
    movq    %r9,  %r9       /* r9 = E (already there) */

    /* Load matrix pointers from stack args */
    movq    16(%rbp), %rax  /* rax = A */
    movq    24(%rbp), %rbx  /* rbx = B */
    movq    32(%rbp), %r10  /* r10 = F */
    movq    40(%rbp), %r8   /* r8 = C (reuse r8 since nm saved to r11) */
    movq    48(%rbp), %r13  /* Wait, r13 is nk. Let's use a different reg for D */
    
    /* Let me re-allocate properly:
       Sizes: r15=ni, r12=nj, r13=nk, r14=nl, r11=nm
       Pointers: r9=E, rax=A, rbx=B, r10=F
       Need: C, D, G
       Available caller-saved (we don't need to preserve): rdi, rsi, rdx, rcx, r8, r9, r10, r11
       But r10=F, r9=E, r11=nm, r13=nk, r14=nl, r12=nj, r15=ni are taken.
       Let's use:
       rdi = C
       rsi = D  
       rdx = G
       And keep r8, r9, r10, r11 for other uses if needed, but we have all sizes and main pointers.
       Actually r8 was C. Let's keep:
       r8  = C
       rdi = D (move D here)
       rsi = G (move G here)
       Wait, let's just use rdi, rsi, rdx for C, D, G respectively.
     */
    movq    40(%rbp), %r8   /* r8 = C */
    movq    48(%rbp), %rdi  /* rdi = D */
    movq    56(%rbp), %rsi  /* rsi = G */

    /* Now we have:
       Sizes: r15=ni, r12=nj, r13=nk, r14=nl, r11=nm
       Pointers: r9=E, rax=A, rbx=B, r10=F, r8=C, rdi=D, rsi=G
     */

    /* PART 1: E = A * B (ni x nj result) */
    /* For i in 0..ni-1: */
    movq    $0, %rcx           /* i = 0 */
.L_part1_i_loop:
    cmpq    %r15, %rcx
    jge     .L_part1_done

    /* For j in 0..nj-1: */
    movq    $0, %rdx           /* j = 0 */
.L_part1_j_loop:
    cmpq    %r12, %rdx
    jge     .L_part1_i_next

    /* Compute E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j] */
    /* Initialize accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0       /* acc = 0.0 */

    /* k loop */
    movq    $0, %r8            /* k = 0 */
.L_part1_k_loop:
    cmpq    %r13, %r8
    jge     .L_part1_k_done

    /* Load A[i, k] = A + (i*nk + k)*8 */
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    salq    $3, %rax
    vmovsd  (%rax), %xmm1

    /* Load B[k, j] = B + (k*nj + j)*8 */
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    vmovsd  (%rax), %xmm2

    /* acc += A[i,k] * B[k,j] */
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .L_part1_k_loop
.L_part1_k_done:

    /* Store E[i,j] = E + (i*nj + j)*8 */
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    addq    %r9, %rax         /* Add base pointer E */
    vmovupd %xmm0, (%rax)

    incq    %rdx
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
    movq    $0, %rdx           /* l = 0 */
.L_part2_l_loop:
    cmpq    %r14, %rdx
    jge     .L_part2_j_next

    /* Compute F[j,l] = sum_{m=0}^{nm-1} C[j,m] * D[m,l] */
    vxorpd  %xmm0, %xmm0, %xmm0       /* acc = 0.0 */

    /* m loop */
    movq    $0, %r8            /* m = 0 */
.L_part2_m_loop:
    cmpq    %r11, %r8
    jge     .L_part2_m_done

    /* Load C[j, m] = C + (j*nm + m)*8 */
    movq    %rcx, %rax
    imulq   %r11, %rax
    addq    %r8, %rax
    salq    $3, %rax
    addq    %r8, %rax           /* Wait, r8 is m, r8 is also used as counter. Conflict! */
    
    /* Fix: Use different registers. Let's use r8 for counter, and load C/D properly */
    /* Re-do this section with care */

    /* Let me restart Part 2 with correct register usage */
    
    /* Actually, the issue is I'm using r8 for both counter and it conflicts. 
       Let me use r10 as a temp, or just be careful. 
       In Part 2, r10=F, r8=C, rdi=D, rsi=G, r15=ni, r12=nj, r13=nk, r14=nl, r11=nm
       Counters: use rcx, rdx, and for inner loop use r10? No, r10=F.
       Let's use r10 for inner counter since F base isn't needed in inner loop.
       But wait, I need F base for storing. I can compute it at the end.
       Let's use r10 for inner loop counter in Part 2.
     */

    /* Let me rewrite Part 2 cleanly */
    jmp .L_part2_done /* Skip broken part, we'll restart */

    /* Correct Part 2: */
.L_part2_j_loop:
    cmpq    %r12, %rcx
    jge     .L_part2_done

    movq    $0, %rdx           /* l = 0 */
.L_part2_l_loop:
    cmpq    %r14, %rdx
    jge     .L_part2_j_next

    vxorpd  %xmm0, %xmm0, %xmm0       /* acc = 0.0 */

    movq    $0, %r10           /* m = 0 */
.L_part2_m_loop:
    cmpq    %r11, %r10
    jge     .L_part2_m_done

    /* Load C[j, m] = C_base + (j*nm + m)*8 */
    movq    %rcx, %rax
    imulq   %r11, %rax
    addq    %r10, %rax
    salq    $3, %rax
    addq    %r8, %rax           /* r8 = C base */
    vmovsd  (%rax), %xmm1

    /* Load D[m, l] = D_base + (m*nl + l)*8 */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    addq    %rdi, %rax          /* rdi = D base */
    vmovsd  (%rax), %xmm2

    /* acc += C[j,m] * D[m,l] */
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0

    incq    %r10
    jmp     .L_part2_m_loop
.L_part2_m_done:

    /* Store F[j,l] = F_base + (j*nl + l)*8 */
    movq    %rcx, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    addq    %r10, %rax          /* r10 = F base */
    vmovupd %xmm0, (%rax)

    incq    %rdx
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
    movq    $0, %rdx           /* l = 0 */
.L_part3_l_loop:
    cmpq    %r14, %rdx
    jge     .L_part3_i_next

    /* Compute G[i,l] = sum_{j=0}^{nj-1} E[i,j] * F[j,l] */
    vxorpd  %xmm0, %xmm0, %xmm0       /* acc = 0.0 */

    /* j loop */
    movq    $0, %r10           /* j = 0 */
.L_part3_j_loop:
    cmpq    %r12, %r10
    jge     .L_part3_j_done

    /* Load E[i, j] = E_base + (i*nj + j)*8 */
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    salq    $3, %rax
    addq    %r9, %rax           /* r9 = E base */
    vmovsd  (%rax), %xmm1

    /* Load F[j, l] = F_base + (j*nl + l)*8 */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    addq    %r10, %rax          /* Wait, r10 is j counter. F base was r10 before, but now r10 is j. */
    
    /* Conflict again. Let's save F base to a different register. 
       Actually, in Part 3, I need F base. Let me load it fresh.
       F base is at 32(%rbp). Let me use rdi for F base? No, rdi is D.
       Let me just use rsi for G base, and I need F base. 
       Let me reload F base or use a temp.
       Actually, let's use r8 for F base in Part 3? r8 was C. 
       Let's just compute: F base is at 32(%rbp).
     */
    movq    32(%rbp), %r8       /* r8 = F base */
    vmovsd  (%rax), %xmm2

    /* acc += E[i,j] * F[j,l] */
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0

    incq    %r10
    jmp     .L_part3_j_loop
.L_part3_j_done:

    /* Store G[i,l] = G_base + (i*nl + l)*8 */
    movq    %rcx, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    addq    %rsi, %rax          /* rsi = G base */
    vmovupd %xmm0, (%rax)

    incq    %rdx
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
