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

    subq    $48, %rsp

    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E

    # Stage 1: E = A * B (ni x nk * nk x nj -> ni x nj)
    xorq    %r12, %r12           # i = 0
L1i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r12
    jge     L1done

    xorq    %r13, %r13           # j = 0
L1j:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r13
    jge     L1inext

    vzeroupper
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %r12, %rcx
    imulq   -24(%rbp), %rcx
    movq    8(%rbp), %rax
    leaq    (%rax,%rcx,8), %r14  # A_row

    movq    %r13, %rcx
    imulq   -24(%rbp), %rcx
    movq    16(%rbp), %rax
    leaq    (%rax,%rcx,8), %r15  # B_col

    xorq    %rbx, %rbx           # k = 0
L1k:
    movq    -24(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L1out

    vmovsd  (%r14,%rbx,8), %xmm1
    vmovsd  (%r15,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rbx
    jmp     L1k

L1out:
    movq    %r12, %rcx
    imulq   -16(%rbp), %rcx
    addq    %r13, %rcx
    movq    -48(%rbp), %rax
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %r13
    jmp     L1j

L1inext:
    incq    %r12
    jmp     L1i

L1done:

    # Stage 2: F = C * D (nj x nm * nm x nl -> nj x nl)
    xorq    %r12, %r12           # i = 0
L2i:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r12
    jge     L2done

    xorq    %r13, %r13           # j = 0
L2j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r13
    jge     L2inext

    vzeroupper
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %r12, %rcx
    imulq   -40(%rbp), %rcx
    movq    32(%rbp), %rax
    leaq    (%rax,%rcx,8), %r14  # C_row

    movq    %r13, %rcx
    imulq   -40(%rbp), %rcx
    movq    40(%rbp), %rax
    leaq    (%rax,%rcx,8), %r15  # D_col

    xorq    %rbx, %rbx           # k = 0
L2k:
    movq    -40(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L2out

    vmovsd  (%r14,%rbx,8), %xmm1
    vmovsd  (%r15,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rbx
    jmp     L2k

L2out:
    movq    %r12, %rcx
    imulq   -32(%rbp), %rcx
    addq    %r13, %rcx
    movq    24(%rbp), %rax
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %r13
    jmp     L2j

L2inext:
    incq    %r12
    jmp     L2i

L2done:

    # Stage 3: G = E * F (ni x nj * nj x nl -> ni x nl)
    xorq    %r12, %r12           # i = 0
L3i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r12
    jge     L3done

    xorq    %r13, %r13           # j = 0
L3j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r13
    jge     L3inext

    vzeroupper
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %r12, %rcx
    imulq   -16(%rbp), %rcx
    movq    -48(%rbp), %rax
    leaq    (%rax,%rcx,8), %r14  # E_row

    movq    %r13, %rcx
    imulq   -16(%rbp), %rcx
    movq    24(%rbp), %rax
    leaq    (%rax,%rcx,8), %r15  # F_col

    xorq    %rbx, %rbx           # k = 0
L3k:
    movq    -16(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L3out

    vmovsd  (%r14,%rbx,8), %xmm1
    vmovsd  (%r15,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rbx
    jmp     L3k

L3out:
    movq    %r12, %rcx
    imulq   -32(%rbp), %rcx
    addq    %r13, %rcx
    movq    48(%rbp), %rax
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %r13
    jmp     L3j

L3inext:
    incq    %r12
    jmp     L3i

L3done:

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
