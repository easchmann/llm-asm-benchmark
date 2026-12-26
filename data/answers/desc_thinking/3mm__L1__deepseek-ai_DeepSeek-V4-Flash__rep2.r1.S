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
    
    /* Arguments:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
       r9 = E, 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 
       40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
    */
    movq    %rdi, %r10          /* ni */
    movq    %rsi, %r11          /* nj */
    movq    %rdx, %r12          /* nk */
    movq    %rcx, %r13          /* nl */
    movq    %r8,  %r14          /* nm */
    movq    %r9,  %r15          /* E */

    /* ============ Compute E = A * B ============ */
    /* E is ni x nj, A is ni x nk, B is nk x nj */
    
    xorl    %ebx, %ebx         /* i = 0 */
.L_Ei:
    cmpq    %r10, %rbx
    jge     .L_E_done
    
    xorl    %r8d, %r8d         /* j = 0 */
.L_Ej:
    cmpq    %r11, %r8
    jge     .L_E_next_i
    
    movq    16(%rbp), %rax     /* A */
    movq    24(%rbp), %rcx     /* B */
    
    /* A_row = A + i*nk */
    movq    %rbx, %rdx
    imulq   %r12, %rdx
    leaq    (%rax,%rdx,8), %rsi
    
    xorps   %xmm0, %xmm0
    xorl    %edi, %edi         /* k = 0 */
    
.L_Ek:
    cmpq    %r12, %rdi
    jge     .L_E_store
    
    movsd   (%rsi,%rdi,8), %xmm1
    
    /* B[k][j] at B + (k*nj + j)*8 */
    movq    %rdi, %rax
    imulq   %r11, %rax
    addq    %r8, %rax
    movsd   (%rcx,%rax,8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdi
    jmp     .L_Ek
    
.L_E_store:
    movq    %r15, %rax
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    addq    %r8, %rdx
    movsd   %xmm0, (%rax,%rdx,8)
    
    incq    %r8
    jmp     .L_Ej
    
.L_E_next_i:
    incq    %rbx
    jmp     .L_Ei
    
.L_E_done:

    /* ============ Compute F = C * D ============ */
    /* C is nj x nm, D is nm x nl, F is nj x nl */
    
    movq    32(%rbp), %r15     /* F */
    
    xorl    %ebx, %ebx         /* i = 0 */
.L_Fi:
    cmpq    %r11, %rbx         /* nj */
    jge     .L_F_done
    
    xorl    %r8d, %r8d         /* j = 0 */
.L_Fj:
    cmpq    %r13, %r8          /* nl */
    jge     .L_F_next_i
    
    movq    40(%rbp), %rax     /* C */
    movq    48(%rbp), %rcx     /* D */
    
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    leaq    (%rax,%rdx,8), %rsi
    
    xorps   %xmm0, %xmm0
    xorl    %edi, %edi         /* k = 0 */
    
.L_Fk:
    cmpq    %r14, %rdi         /* nm */
    jge     .L_F_store
    
    movsd   (%rsi,%rdi,8), %xmm1
    
    movq    %rdi, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    movsd   (%rcx,%rax,8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdi
    jmp     .L_Fk
    
.L_F_store:
    movq    %r15, %rax
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    addq    %r8, %rdx
    movsd   %xmm0, (%rax,%rdx,8)
    
    incq    %r8
    jmp     .L_Fj
    
.L_F_next_i:
    incq    %rbx
    jmp     .L_Fi
    
.L_F_done:

    /* ============ Compute G = E * F ============ */
    /* E is ni x nj, F is nj x nl, G is ni x nl */
    movq    56(%rbp), %r15     /* G */
    movq    %r9, %rax          /* E */
    movq    32(%rbp), %rcx     /* F */
    
    xorl    %ebx, %ebx         /* i = 0 */
.L_Gi:
    cmpq    %r10, %rbx         /* ni */
    jge     .L_G_done
    
    xorl    %r8d, %r8d         /* j = 0 */
.L_Gj:
    cmpq    %r13, %r8          /* nl */
    jge     .L_G_next_i
    
    /* Compute E row */
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    leaq    (%rax,%rdx,8), %rsi
    
    xorps   %xmm0, %xmm0
    xorl    %edi, %edi         /* k = 0 */
    
.L_Gk:
    cmpq    %r11, %rdi         /* nj */
    jge     .L_G_store
    
    movsd   (%rsi,%rdi,8), %xmm1
    
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    addq    %r8, %rdx
    movsd   (%rcx,%rdx,8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdi
    jmp     .L_Gk
    
.L_G_store:
    movq    %r15, %rdx
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    movsd   %xmm0, (%rdx,%rax,8)
    
    incq    %r8
    jmp     .L_Gj
    
.L_G_next_i:
    incq    %rbx
    jmp     .L_Gi
    
.L_G_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
    .size mm3, .-mm3
