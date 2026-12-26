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
    subq    $8, %rsp

    movq    %rdi, %r10          /* ni */
    movq    %rsi, %r11          /* nj */
    movq    %rdx, %r12          /* nk */
    movq    %rcx, %r13          /* nl */
    movq    %r8,  %r14          /* nm */
    movq    %r9,  %r15          /* E */

    /* Stack args: A at 16(%rbp), B at 24(%rbp), F at 32(%rbp),
       C at 40(%rbp), D at 48(%rbp), G at 56(%rbp) */

    /* ===== Compute E = A*B ===== */
    xorl    %ebx, %ebx
.L_Ei:
    cmpq    %r10, %rbx
    jge     .L_E_done
    xorl    %r8d, %r8d
.L_Ej:
    cmpq    %r11, %r8
    jge     .L_E_next_i
    movq    16(%rbp), %rax
    movq    24(%rbp), %rcx
    movq    %rbx, %rdx
    imulq   %r12, %rdx
    leaq    (%rax,%rdx,8), %rsi
    xorps   %xmm0, %xmm0
    xorl    %edi, %edi
.L_Ek:
    cmpq    %r12, %rdi
    jge     .L_E_store
    movsd   (%rsi,%rdi,8), %xmm1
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

    /* ===== Compute F = C*D ===== */
    movq    32(%rbp), %r15
    xorl    %ebx, %ebx
.L_Fi:
    cmpq    %r11, %rbx
    jge     .L_F_done
    xorl    %r8d, %r8d
.L_Fj:
    cmpq    %r13, %r8
    jge     .L_F_next_i
    movq    40(%rbp), %rax
    movq    48(%rbp), %rcx
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    leaq    (%rax,%rdx,8), %rsi
    xorps   %xmm0, %xmm0
    xorl    %edi, %edi
.L_Fk:
    cmpq    %r14, %rdi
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

    /* ===== Compute G = E*F ===== */
    movq    56(%rbp), %r15
    movq    %r9, %rax
    movq    32(%rbp), %rcx
    xorl    %ebx, %ebx
.L_Gi:
    cmpq    %r10, %rbx
    jge     .L_G_done
    xorl    %r8d, %r8d
.L_Gj:
    cmpq    %r13, %r8
    jge     .L_G_next_i
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    leaq    (%rax,%rdx,8), %rsi
    xorps   %xmm0, %xmm0
    xorl    %edi, %edi
.L_Gk:
    cmpq    %r11, %rdi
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

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
