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

    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %rbx        # nm

    # Save pointers from stack
    movq    8(%rbp), %rsi     # A
    movq    16(%rbp), %rdx    # B
    movq    24(%rbp), %rcx    # F
    movq    32(%rbp), %r8     # C
    movq    40(%rbp), %r9     # D
    movq    48(%rbp), %rax    # G

    # Save E from original register r9
    movq    %r9, -8(%rbp)     # store E on stack

    # ------------------- Compute E = A * B -------------------
    movq    -8(%rbp), %rdi    # E
    xorl    %r10d, %r10d      # i = 0
.L_E_i:
    cmpq    %r15, %r10
    jge     .L_E_done
    xorl    %r11d, %r11d      # j = 0
.L_E_j:
    cmpq    %r14, %r11
    jge     .L_E_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r12d, %r12d      # k = 0
.L_E_k:
    # A[i*nk + k]
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r12, %rax
    movsd   (%rsi,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # B[k*nj + j]
    movq    %r12, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %r12
    cmpq    %r13, %r12
    jl      .L_E_k
    # store
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %r11
    jmp     .L_E_j
.L_E_next_i:
    incq    %r10
    jmp     .L_E_i
.L_E_done:

    # ------------------- Compute F = C * D -------------------
    movq    %rcx, %rdi        # F
    xorl    %r10d, %r10d      # i = 0
.L_F_i:
    cmpq    %r14, %r10
    jge     .L_F_done
    xorl    %r11d, %r11d      # j = 0
.L_F_j:
    cmpq    %r12, %r11
    jge     .L_F_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r13d, %r13d      # k = 0
.L_F_k:
    # C[i*nm + k]
    movq    %r10, %rax
    imulq   %rbx, %rax
    addq    %r13, %rax
    movsd   (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # D[k*nl + j]
    movq    %r13, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    vmovupd (%r9,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %r13
    cmpq    %rbx, %r13
    jl      .L_F_k
    # store
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %r11
    jmp     .L_F_j
.L_F_next_i:
    incq    %r10
    jmp     .L_F_i
.L_F_done:

    # ------------------- Compute G = E * F -------------------
    # E at -8(%rbp), F in %rcx, G in %rax
    movq    -8(%rbp), %rsi    # E
    movq    %rcx, %rdx        # F
    movq    %rax, %rdi        # G
    xorl    %r10d, %r10d      # i = 0
.L_G_i:
    cmpq    %r15, %r10
    jge     .L_G_done
    xorl    %r11d, %r11d      # j = 0
.L_G_j:
    cmpq    %r12, %r11
    jge     .L_G_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r13d, %r13d      # k = 0
.L_G_k:
    # E[i*nj + k]
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r13, %rax
    movsd   (%rsi,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # F[k*nl + j]
    movq    %r13, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %r13
    cmpq    %r14, %r13
    jl      .L_G_k
    # store
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %r11
    jmp     .L_G_j
.L_G_next_i:
    incq    %r10
    jmp     .L_G_i
.L_G_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
