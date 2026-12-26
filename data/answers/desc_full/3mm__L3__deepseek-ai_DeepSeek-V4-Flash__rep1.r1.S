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

    # Save arguments that are in registers
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %rbx        # nm
    movq    %r9,  %rdi        # E  (in r9)

    # Retrieve stack arguments: A, B, F, C, D, G
    movq    16(%rbp), %rsi    # A   (first stack arg after return addr & saved rbp)
    movq    24(%rbp), %rdx    # B
    movq    32(%rbp), %rcx    # F
    movq    40(%rbp), %r8     # C
    movq    48(%rbp), %r9     # D
    movq    56(%rbp), %rax    # G

    # Save pointers on stack for later
    pushq   %rdi              # E
    pushq   %rsi              # A
    pushq   %rdx              # B
    pushq   %rcx              # F
    pushq   %r8               # C
    pushq   %r9               # D
    pushq   %rax              # G

    # ------------------- Compute E = A * B -------------------
    movq    %r15, %r10        # i = 0
    xorl    %r10d, %r10d
.L_E_i:
    cmpq    %r15, %r10
    jge     .L_E_done
    xorl    %r11d, %r11d      # j = 0
.L_E_j:
    cmpq    %r14, %r11
    jge     .L_E_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r12d, %r12d      # k = 0 (but use a temp)
    movq    %r13, %rdi        # nk
    xorl    %eax, %eax        # k = 0
.L_E_k:
    # A[i*nk + k]
    movq    %r10, %r9
    imulq   %r13, %r9
    addq    %rax, %r9
    movq    8(%rbp), %rsi     # A
    movsd   (%rsi,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # B[k*nj + j]
    movq    %rax, %r9
    imulq   %r14, %r9
    addq    %r11, %r9
    movq    16(%rbp), %rdx    # B
    vmovupd (%rdx,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    cmpq    %r13, %rax
    jl      .L_E_k
    # store
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    movq    (%rsp), %rdi      # E (top of stack, but need offset—will fix)
    # Actually use the saved E from stack offset 56(%rbp)
    movq    56(%rbp), %rdi    # E
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %r11
    jmp     .L_E_j
.L_E_next_i:
    incq    %r10
    jmp     .L_E_i
.L_E_done:

    # ------------------- Compute F = C * D -------------------
    movq    %r14, %r10        # i = 0
    xorl    %r10d, %r10d
.L_F_i:
    cmpq    %r14, %r10
    jge     .L_F_done
    xorl    %r11d, %r11d      # j = 0
.L_F_j:
    cmpq    %r12, %r11
    jge     .L_F_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax        # k = 0
.L_F_k:
    # C[i*nm + k]
    movq    %r10, %r9
    imulq   %rbx, %r9
    addq    %rax, %r9
    movq    40(%rbp), %r8     # C
    movsd   (%r8,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # D[k*nl + j]
    movq    %rax, %r9
    imulq   %r12, %r9
    addq    %r11, %r9
    movq    48(%rbp), %r9     # D
    vmovupd (%r9,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_F_k
    # store
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    movq    32(%rbp), %rdi    # F
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %r11
    jmp     .L_F_j
.L_F_next_i:
    incq    %r10
    jmp     .L_F_i
.L_F_done:

    # ------------------- Compute G = E * F -------------------
    movq    %r15, %r10        # i = 0
    xorl    %r10d, %r10d
.L_G_i:
    cmpq    %r15, %r10
    jge     .L_G_done
    xorl    %r11d, %r11d      # j = 0
.L_G_j:
    cmpq    %r12, %r11
    jge     .L_G_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax        # k = 0
.L_G_k:
    # E[i*nj + k]
    movq    %r10, %r9
    imulq   %r14, %r9
    addq    %rax, %r9
    movq    56(%rbp), %rsi    # E
    movsd   (%rsi,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # F[k*nl + j]
    movq    %rax, %r9
    imulq   %r12, %r9
    addq    %r11, %r9
    movq    32(%rbp), %rdx    # F
    vmovupd (%rdx,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    cmpq    %r14, %rax
    jl      .L_G_k
    # store
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    movq    64(%rbp), %rdi    # G  (last stack arg)
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %r11
    jmp     .L_G_j
.L_G_next_i:
    incq    %r10
    jmp     .L_G_i
.L_G_done:

    addq    $56, %rsp         # clean up saved pointers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
