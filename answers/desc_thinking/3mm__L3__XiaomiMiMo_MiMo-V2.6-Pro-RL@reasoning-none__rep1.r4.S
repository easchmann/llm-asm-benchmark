.globl mm3
.type mm3, @function

mm3:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $80, %rsp

    # Save register args to stack
    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E

    # Stack args:
    # 16(%rbp) = A
    # 24(%rbp) = B
    # 32(%rbp) = F
    # 40(%rbp) = C
    # 48(%rbp) = D
    # 56(%rbp) = G

    # ===== Stage 1: E = A * B (ni x nk * nk x nj -> ni x nj) =====
    xorq    %r12, %r12         # i = 0
L1i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r12
    jge     L1done

    movq    %r12, %rcx
    imulq   -24(%rbp), %rcx    # i * nk
    movq    16(%rbp), %rax     # A
    leaq    (%rax,%rcx,8), %r14  # A row i

    xorq    %r13, %r13         # j = 0
L1j:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r13
    jge     L1inext

    vpxor   %ymm0, %ymm0, %ymm0

    movq    24(%rbp), %r15     # B
    movq    %r13, %rax
    leaq    (%r15,%rax,8), %r15  # B col j base

    xorq    %rbx, %rbx         # k = 0
L1k:
    movq    -24(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L1kend

    vmovsd  (%r14,%rbx,8), %xmm1  # A[i][k]
    movq    %rbx, %rcx
    imulq   -16(%rbp), %rcx       # k * nj
    vmovsd  (%r15,%rcx,8), %xmm2  # B[k][j]
    vfmadd132sd %xmm2, %xmm0, %xmm1  # doesn't fit well, use 231

    # Actually use mulpd/add style to be safe:
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rbx
    jmp     L1k

L1kend:
    movq    %r12, %rcx
    imulq   -16(%rbp), %rcx
    addq    %r13, %rcx
    movq    -48(%rbp), %rax     # E
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %r13
    jmp     L1j

L1inext:
    incq    %r12
    jmp     L1i

L1done:

    # ===== Stage 2: F = C * D (nj x nm * nm x nl -> nj x nl) =====
    xorq    %r12, %r12         # i = 0 (nj)
L2i:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r12
    jge     L2done

    movq    %r12, %rcx
    imulq   -40(%rbp), %rcx    # i * nm
    movq    40(%rbp), %rax     # C
    leaq    (%rax,%rcx,8), %r14  # C row i

    xorq    %r13, %r13         # j = 0 (nl)
L2j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r13
    jge     L2inext

    vpxor   %ymm0, %ymm0, %ymm0

    movq    48(%rbp), %r15     # D
    movq    %r13, %rax
    leaq    (%r15,%rax,8), %r15  # D col j base

    xorq    %rbx, %rbx         # k = 0 (nm)
L2k:
    movq    -40(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L2kend

    vmovsd  (%r14,%rbx,8), %xmm1
    movq    %rbx, %rcx
    imulq   -32(%rbp), %rcx
    vmovsd  (%r15,%rcx,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rbx
    jmp     L2k

L2kend:
    movq    %r12, %rcx
    imulq   -32(%rbp), %rcx
    addq    %r13, %rcx
    movq    32(%rbp), %rax     # F
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %r13
    jmp     L2j

L2inext:
    incq    %r12
    jmp     L2i

L2done:

    # ===== Stage 3: G = E * F (ni x nj * nj x nl -> ni x nl) =====
    xorq    %r12, %r12         # i = 0 (ni)
L3i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r12
    jge     L3done

    movq    %r12, %rcx
    imulq   -16(%rbp), %rcx    # i * nj
    movq    -48(%rbp), %rax    # E
    leaq    (%rax,%rcx,8), %r14  # E row i

    xorq    %r13, %r13         # j = 0 (nl)
L3j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r13
    jge     L3inext

    vpxor   %ymm0, %ymm0, %ymm0

    movq    32(%rbp), %r15     # F
    movq    %r13, %rax
    leaq    (%r15,%rax,8), %r15  # F col j base

    xorq    %rbx, %rbx         # k = 0 (nj)
L3k:
    movq    -16(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L3kend

    vmovsd  (%r14,%rbx,8), %xmm1  # E[i][k]
    movq    %rbx, %rcx
    imulq   -32(%rbp), %rcx       # k * nl
    vmovsd  (%r15,%rcx,8), %xmm2  # F[k][j]
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rbx
    jmp     L3k

L3kend:
    movq    %r12, %rcx
    imulq   -32(%rbp), %rcx
    addq    %r13, %rcx
    movq    56(%rbp), %rax     # G
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %r13
    jmp     L3j

L3inext:
    incq    %r12
    jmp     L3i

L3done:

    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
