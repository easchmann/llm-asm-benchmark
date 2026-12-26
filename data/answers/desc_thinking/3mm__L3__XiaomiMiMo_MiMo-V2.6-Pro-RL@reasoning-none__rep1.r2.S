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

    subq    $80, %rsp

    # Save register args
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

    # ===== Stage 1: E = A * B =====
    # E(i,j) = sum_k A(i,k) * B(k,j)
    # A is ni x nk, A(i,k) at A[i*nk + k]
    # B is nk x nj, B(k,j) at B[k*nj + j]
    # E is ni x nj, E(i,j) at E[i*nj + j]

    xorq    %r12, %r12         # i
L1i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r12
    jge     L1done

    # A_row = A + i*nk*8
    movq    %r12, %rcx
    imulq   -24(%rbp), %rcx    # i*nk
    movq    16(%rbp), %rax
    leaq    (%rax,%rcx,8), %r14  # A_row

    xorq    %r13, %r13         # j
L1j:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r13
    jge     L1inext

    vxorpd  %ymm0, %ymm0, %ymm0

    # B_col = B + j*8 (B(k,j) at B + k*nj*8 + j*8)
    movq    24(%rbp), %r15
    movq    %r13, %rax
    leaq    (%r15,%rax,8), %r15 # B_col start = B + j*8

    xorq    %rbx, %rbx         # k
L1k:
    movq    -24(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L1out

    vmovsd  (%r14,%rbx,8), %xmm1        # A(i,k)
    # B(k,j) at B + k*nj*8 + j*8 = r15 + k*nj*8
    movq    %rbx, %rcx
    imulq   -16(%rbp), %rcx    # k*nj
    vmovsd  (%r15,%rcx,8), %xmm2        # B(k,j)
    vfmadd231sd %xmm1, %xmm2, %ymm0

    incq    %rbx
    jmp     L1k

L1out:
    # E(i,j) at E + i*nj*8 + j*8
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

    # ===== Stage 2: F = C * D =====
    # F(i,j) = sum_k C(i,k) * D(k,j)
    # C is nj x nm, C(i,k) at C[i*nm + k]
    # D is nm x nl, D(k,j) at D[k*nl + j]
    # F is nj x nl, F(i,j) at F[i*nl + j]

    xorq    %r12, %r12         # i
L2i:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r12
    jge     L2done

    # C_row = C + i*nm*8
    movq    %r12, %rcx
    imulq   -40(%rbp), %rcx
    movq    40(%rbp), %rax
    leaq    (%rax,%rcx,8), %r14  # C_row

    xorq    %r13, %r13         # j
L2j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r13
    jge     L2inext

    vxorpd  %ymm0, %ymm0, %ymm0

    # D_col = D + j*8
    movq    48(%rbp), %r15
    movq    %r13, %rax
    leaq    (%r15,%rax,8), %r15

    xorq    %rbx, %rbx         # k
L2k:
    movq    -40(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L2out

    vmovsd  (%r14,%rbx,8), %xmm1        # C(i,k)
    # D(k,j) at D + k*nl*8 + j*8 = r15 + k*nl*8
    movq    %rbx, %rcx
    imulq   -32(%rbp), %rcx    # k*nl
    vmovsd  (%r15,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %ymm0

    incq    %rbx
    jmp     L2k

L2out:
    # F(i,j) at F + i*nl*8 + j*8
    movq    %r12, %rcx
    imulq   -32(%rbp), %rcx
    addq    %r13, %rcx
    movq    32(%rbp), %rax
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %r13
    jmp     L2j

L2inext:
    incq    %r12
    jmp     L2i

L2done:

    # ===== Stage 3: G = E * F =====
    # G(i,j) = sum_k E(i,k) * F(k,j)
    # E is ni x nj, E(i,k) at E[i*nj + k]
    # F is nj x nl, F(k,j) at F[k*nl + j]
    # G is ni x nl, G(i,j) at G[i*nl + j]

    xorq    %r12, %r12         # i
L3i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r12
    jge     L3done

    # E_row = E + i*nj*8
    movq    %r12, %rcx
    imulq   -16(%rbp), %rcx
    movq    -48(%rbp), %rax
    leaq    (%rax,%rcx,8), %r14  # E_row

    xorq    %r13, %r13         # j
L3j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r13
    jge     L3inext

    vxorpd  %ymm0, %ymm0, %ymm0

    # F_col = F + j*8
    movq    32(%rbp), %r15
    movq    %r13, %rax
    leaq    (%r15,%rax,8), %r15

    xorq    %rbx, %rbx         # k
L3k:
    movq    -16(%rbp), %rax
    cmpq    %rax, %rbx
    jge     L3out

    vmovsd  (%r14,%rbx,8), %xmm1        # E(i,k)
    # F(k,j) at F + k*nl*8 + j*8 = r15 + k*nl*8
    movq    %rbx, %rcx
    imulq   -32(%rbp), %rcx    # k*nl
    vmovsd  (%r15,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %ymm0

    incq    %rbx
    jmp     L3k

L3out:
    # G(i,j) at G + i*nl*8 + j*8
    movq    %r12, %rcx
    imulq   -32(%rbp), %rcx
    addq    %r13, %rcx
    movq    56(%rbp), %rax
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
