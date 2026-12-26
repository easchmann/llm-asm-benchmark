.section .text
.globl mm3
.type mm3, @function
.align 16
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (after pushes, original rsp = rsp + 48)
    # Arguments on stack: A, B, F, C, D, G at offsets 8,16,24,32,40,48 from original rsp
    movq    56(%rsp), %r10      # A
    movq    64(%rsp), %r11      # B
    movq    72(%rsp), %r9       # F
    movq    80(%rsp), %r8       # C
    movq    88(%rsp), %rcx      # D
    movq    96(%rsp), %rdx      # G

    # Move register arguments to permanent registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %rbp          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r13          # nl
    movq    %r8,  %r14          # nm
    movq    %r9,  %r15          # E

    # ---------------------------------------------------------
    # First multiplication: E = A * B   (ni x nk * nk x nj -> ni x nj)
    # Save registers not needed: r8(C), rcx(D), r9(F), rdx(G), r13(nl), r14(nm)
    pushq   %r8
    pushq   %rcx
    pushq   %r9
    pushq   %rdx
    pushq   %r13
    pushq   %r14

    # Registers for first multiply:
    # %rbx = ni, %rbp = nj, %r12 = nk
    # %r10 = A, %r11 = B, %r15 = E
    # Temporaries: %rax = i, %rdi = j, %rsi = k
    #              %r8 = A_offset, %r9 = B_offset, %rcx = E_offset
    xorq    %rax, %rax
.L_i1:
    cmpq    %rbx, %rax
    jge     .L_end_i1

    xorq    %rdi, %rdi
.L_j1:
    cmpq    %rbp, %rdi
    jge     .L_end_j1

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rsi, %rsi
.L_k1:
    cmpq    %r12, %rsi
    jge     .L_end_k1

    # A_offset = (i * nk + k) * 8
    movq    %rax, %r8
    imulq   %r12, %r8
    addq    %rsi, %r8
    salq    $3, %r8
    vmovsd  (%r10,%r8), %xmm1

    # B_offset = (k * nj + j) * 8
    movq    %rsi, %r9
    imulq   %rbp, %r9
    addq    %rdi, %r9
    salq    $3, %r9
    vmovsd  (%r11,%r9), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rsi
    jmp     .L_k1
.L_end_k1:

    # E_offset = (i * nj + j) * 8
    movq    %rax, %rcx
    imulq   %rbp, %rcx
    addq    %rdi, %rcx
    salq    $3, %rcx
    vmovsd  %xmm0, (%r15,%rcx)

    incq    %rdi
    jmp     .L_j1
.L_end_j1:

    incq    %rax
    jmp     .L_i1
.L_end_i1:

    # Restore saved registers
    popq    %r14
    popq    %r13
    popq    %rdx
    popq    %r9
    popq    %rcx
    popq    %r8

    # ---------------------------------------------------------
    # Second multiplication: F = C * D   (nj x nm * nm x nl -> nj x nl)
    # Save registers not needed: r10(A), r11(B), rbx(ni), r12(nk), rdx(G)
    pushq   %r10
    pushq   %r11
    pushq   %rbx
    pushq   %r12
    pushq   %rdx

    # Registers for second multiply:
    # %rbp = nj, %r14 = nm, %r13 = nl
    # %r8 = C, %rcx = D, %r9 = F
    # Temporaries: %rax = i, %rdi = j, %rsi = k
    #              %rbx = C_offset, %r12 = D_offset, %r10 = F_offset
    xorq    %rax, %rax
.L_i2:
    cmpq    %rbp, %rax
    jge     .L_end_i2

    xorq    %rdi, %rdi
.L_j2:
    cmpq    %r13, %rdi
    jge     .L_end_j2

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rsi, %rsi
.L_k2:
    cmpq    %r14, %rsi
    jge     .L_end_k2

    # C_offset = (i * nm + k) * 8
    movq    %rax, %rbx
    imulq   %r14, %rbx
    addq    %rsi, %rbx
    salq    $3, %rbx
    vmovsd  (%r8,%rbx), %xmm1

    # D_offset = (k * nl + j) * 8
    movq    %rsi, %r12
    imulq   %r13, %r12
    addq    %rdi, %r12
    salq    $3, %r12
    vmovsd  (%rcx,%r12), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rsi
    jmp     .L_k2
.L_end_k2:

    # F_offset = (i * nl + j) * 8
    movq    %rax, %r10
    imulq   %r13, %r10
    addq    %rdi, %r10
    salq    $3, %r10
    vmovsd  %xmm0, (%r9,%r10)

    incq    %rdi
    jmp     .L_j2
.L_end_j2:

    incq    %rax
    jmp     .L_i2
.L_end_i2:

    # Restore saved registers
    popq    %rdx
    popq    %r12
    popq    %rbx
    popq    %r11
    popq    %r10

    # ---------------------------------------------------------
    # Third multiplication: G = E * F   (ni x nj * nj x nl -> ni x nl)
    # Registers: %rbx = ni, %rbp = nj, %r13 = nl
    #            %r15 = E, %r9 = F, %rdx = G
    # Temporaries: %rax = i, %rdi = j, %rsi = k
    #              %r12 = E_offset, %r14 = F_offset, %r10 = G_offset
    xorq    %rax, %rax
.L_i3:
    cmpq    %rbx, %rax
    jge     .L_end_i3

    xorq    %rdi, %rdi
.L_j3:
    cmpq    %r13, %rdi
    jge     .L_end_j3

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rsi, %rsi
.L_k3:
    cmpq    %rbp, %rsi
    jge     .L_end_k3

    # E_offset = (i * nj + k) * 8
    movq    %rax, %r12
    imulq   %rbp, %r12
    addq    %rsi, %r12
    salq    $3, %r12
    vmovsd  (%r15,%r12), %xmm1

    # F_offset = (k * nl + j) * 8
    movq    %rsi, %r14
    imulq   %r13, %r14
    addq    %rdi, %r14
    salq    $3, %r14
    vmovsd  (%r9,%r14), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rsi
    jmp     .L_k3
.L_end_k3:

    # G_offset = (i * nl + j) * 8
    movq    %rax, %r10
    imulq   %r13, %r10
    addq    %rdi, %r10
    salq    $3, %r10
    vmovsd  %xmm0, (%rdx,%r10)

    incq    %rdi
    jmp     .L_j3
.L_end_j3:

    incq    %rax
    jmp     .L_i3
.L_end_i3:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
