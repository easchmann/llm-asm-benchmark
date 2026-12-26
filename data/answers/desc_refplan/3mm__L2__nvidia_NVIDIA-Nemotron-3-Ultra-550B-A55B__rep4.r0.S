.text
.globl mm3
.type mm3, @function

mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After pushes, stack arguments are at:
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
    # Registers on entry (System V):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    ################################################################
    # Product 1: E = A * B   (ni x nk * nk x nj -> ni x nj)
    ################################################################
    movq    56(%rsp), %r14          # Y_base = A
    movq    64(%rsp), %r12          # Z_base = B
    movq    %r9, %r13               # X_base = E
    movq    %rsi, %r10              # q = nj
    andq    $-4, %r10               # r10 = q & -4 (vector loop limit)
    movq    %rdx, %r11              # r = nk (inner dimension limit)
    xorq    %rbx, %rbx              # i = 0

.L1_i_loop:
    cmpq    %rdi, %rbx              # compare i with ni (p)
    jge     .L1_i_loop_end

    # Zero row i of X (length q)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L1_zero_vec:
    cmpq    %r10, %rax
    jge     .L1_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_zero_vec
.L1_zero_scalar:
    cmpq    %rsi, %rax              # q = nj
    jge     .L1_zero_end
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_zero_scalar
.L1_zero_end:

    # Inner loop over k
    movq    %r12, %r15              # r15 = current row of Z (starts at Z_base)
    xorq    %rbp, %rbp              # k = 0

.L1_k_loop:
    cmpq    %r11, %rbp              # compare k with nk (r)
    jge     .L1_k_loop_end

    # Broadcast Y[i][k] (A[i][k]) into ymm0
    vbroadcastsd (%r14,%rbp,8), %ymm0

    # Vector loop over j (step 4)
    xorq    %rax, %rax
.L1_j_vec:
    cmpq    %r10, %rax
    jge     .L1_j_scalar

    vmovupd (%r15,%rax,8), %ymm1    # load Z[k][j]   (B[k][j])
    vmovupd (%r13,%rax,8), %ymm2    # load X[i][j]   (E[i][j])
    vmulpd  %ymm1, %ymm0, %ymm3     # ymm3 = Y[i][k] * Z[k][j]
    vaddpd  %ymm3, %ymm2, %ymm2     # ymm2 = X[i][j] + ymm3
    vmovupd %ymm2, (%r13,%rax,8)    # store X[i][j]

    addq    $4, %rax
    jmp     .L1_j_vec

.L1_j_scalar:
    cmpq    %rsi, %rax              # q = nj
    jge     .L1_j_end

    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1            # xmm0 holds broadcast scalar
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r13,%rax,8)

    incq    %rax
    jmp     .L1_j_scalar

.L1_j_end:
    # Advance to next row of Z (each row has q = nj elements)
    leaq    (%r15,%rsi,8), %r15     # r15 += nj*8
    incq    %rbp
    jmp     .L1_k_loop

.L1_k_loop_end:
    # Advance to next row of X and Y
    leaq    (%r13,%rsi,8), %r13     # r13 += nj*8 (X row stride)
    leaq    (%r14,%rdx,8), %r14     # r14 += nk*8 (Y row stride)
    incq    %rbx
    jmp     .L1_i_loop

.L1_i_loop_end:

    ################################################################
    # Product 2: F = C * D   (nj x nm * nm x nl -> nj x nl)
    ################################################################
    movq    80(%rsp), %r14          # Y_base = C
    movq    88(%rsp), %r12          # Z_base = D
    movq    72(%rsp), %r13          # X_base = F
    movq    %rcx, %r10              # q = nl
    andq    $-4, %r10
    movq    %r8, %r11               # r = nm
    xorq    %rbx, %rbx              # i = 0

.L2_i_loop:
    cmpq    %rsi, %rbx              # compare i with nj (p)
    jge     .L2_i_loop_end

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L2_zero_vec:
    cmpq    %r10, %rax
    jge     .L2_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L2_zero_vec
.L2_zero_scalar:
    cmpq    %rcx, %rax              # q = nl
    jge     .L2_zero_end
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .L2_zero_scalar
.L2_zero_end:

    movq    %r12, %r15
    xorq    %rbp, %rbp

.L2_k_loop:
    cmpq    %r11, %rbp              # compare k with nm (r)
    jge     .L2_k_loop_end

    vbroadcastsd (%r14,%rbp,8), %ymm0

    xorq    %rax, %rax
.L2_j_vec:
    cmpq    %r10, %rax
    jge     .L2_j_scalar

    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .L2_j_vec

.L2_j_scalar:
    cmpq    %rcx, %rax              # q = nl
    jge     .L2_j_end

    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r13,%rax,8)

    incq    %rax
    jmp     .L2_j_scalar

.L2_j_end:
    leaq    (%r15,%rcx,8), %r15     # r15 += nl*8 (Z row stride)
    incq    %rbp
    jmp     .L2_k_loop

.L2_k_loop_end:
    leaq    (%r13,%rcx,8), %r13     # r13 += nl*8 (X row stride)
    leaq    (%r14,%r8,8), %r14      # r14 += nm*8 (Y row stride)
    incq    %rbx
    jmp     .L2_i_loop

.L2_i_loop_end:

    ################################################################
    # Product 3: G = E * F   (ni x nj * nj x nl -> ni x nl)
    ################################################################
    movq    %r9, %r14               # Y_base = E
    movq    72(%rsp), %r12          # Z_base = F
    movq    96(%rsp), %r13          # X_base = G
    movq    %rcx, %r10              # q = nl
    andq    $-4, %r10
    movq    %rsi, %r11              # r = nj
    xorq    %rbx, %rbx              # i = 0

.L3_i_loop:
    cmpq    %rdi, %rbx              # compare i with ni (p)
    jge     .L3_i_loop_end

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L3_zero_vec:
    cmpq    %r10, %rax
    jge     .L3_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L3_zero_vec
.L3_zero_scalar:
    cmpq    %rcx, %rax              # q = nl
    jge     .L3_zero_end
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .L3_zero_scalar
.L3_zero_end:

    movq    %r12, %r15
    xorq    %rbp, %rbp

.L3_k_loop:
    cmpq    %r11, %rbp              # compare k with nj (r)
    jge     .L3_k_loop_end

    vbroadcastsd (%r14,%rbp,8), %ymm0

    xorq    %rax, %rax
.L3_j_vec:
    cmpq    %r10, %rax
    jge     .L3_j_scalar

    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .L3_j_vec

.L3_j_scalar:
    cmpq    %rcx, %rax              # q = nl
    jge     .L3_j_end

    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r13,%rax,8)

    incq    %rax
    jmp     .L3_j_scalar

.L3_j_end:
    leaq    (%r15,%rcx,8), %r15     # r15 += nl*8
    incq    %rbp
    jmp     .L3_k_loop

.L3_k_loop_end:
    leaq    (%r13,%rcx,8), %r13     # r13 += nl*8
    leaq    (%r14,%rsi,8), %r14     # r14 += nj*8
    incq    %rbx
    jmp     .L3_i_loop

.L3_i_loop_end:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size mm3, .-mm3
