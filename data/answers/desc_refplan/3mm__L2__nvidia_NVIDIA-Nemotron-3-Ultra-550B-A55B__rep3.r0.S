.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # After pushes, stack arguments are at:
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
    # Registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    ############################################################
    # Multiplication 1: E = A * B
    # p = ni (rdi), r = nk (rdx), q = nj (rsi)
    # X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
    ############################################################
    mov 56(%rsp), %r14        # Y = A
    mov 64(%rsp), %r12        # Z = B
    mov %r9, %r13             # X = E
    mov %rsi, %r10
    and $~3, %r10             # r10 = nj & -4
    xor %rbx, %rbx            # i = 0
.L1_i:
    # Zero row i of X
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.L1_zero_vec:
    cmp %r10, %rax
    jge .L1_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    add $4, %rax
    jmp .L1_zero_vec
.L1_zero_scalar:
    cmp %rsi, %rax
    jge .L1_zero_done
    vmovsd %xmm0, (%r13,%rax,8)
    inc %rax
    jmp .L1_zero_scalar
.L1_zero_done:
    mov %r12, %r15            # r15 = Z
    xor %rbp, %rbp            # k = 0
.L1_k:
    vbroadcastsd (%r14), %ymm0
    xor %rax, %rax
.L1_j_vec:
    cmp %r10, %rax
    jge .L1_j_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add $4, %rax
    jmp .L1_j_vec
.L1_j_scalar:
    cmp %rsi, %rax
    jge .L1_j_done
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    jmp .L1_j_scalar
.L1_j_done:
    add $8, %r14              # next element in Y row
    lea (%r15,%rsi,8), %r15   # r15 += nj*8 (next row of Z)
    inc %rbp
    cmp %rdx, %rbp            # nk
    jl .L1_k
    lea (%r13,%rsi,8), %r13   # r13 += nj*8 (next row of X)
    inc %rbx
    cmp %rdi, %rbx            # ni
    jl .L1_i

    ############################################################
    # Multiplication 2: F = C * D
    # p = nj (rsi), r = nm (r8), q = nl (rcx)
    # X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
    ############################################################
    mov 80(%rsp), %r14        # Y = C
    mov 88(%rsp), %r12        # Z = D
    mov 72(%rsp), %r13        # X = F
    mov %rcx, %r10
    and $~3, %r10             # r10 = nl & -4
    xor %rbx, %rbx            # i = 0
.L2_i:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.L2_zero_vec:
    cmp %r10, %rax
    jge .L2_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    add $4, %rax
    jmp .L2_zero_vec
.L2_zero_scalar:
    cmp %rcx, %rax
    jge .L2_zero_done
    vmovsd %xmm0, (%r13,%rax,8)
    inc %rax
    jmp .L2_zero_scalar
.L2_zero_done:
    mov %r12, %r15
    xor %rbp, %rbp
.L2_k:
    vbroadcastsd (%r14), %ymm0
    xor %rax, %rax
.L2_j_vec:
    cmp %r10, %rax
    jge .L2_j_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add $4, %rax
    jmp .L2_j_vec
.L2_j_scalar:
    cmp %rcx, %rax
    jge .L2_j_done
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    jmp .L2_j_scalar
.L2_j_done:
    add $8, %r14
    lea (%r15,%rcx,8), %r15   # r15 += nl*8
    inc %rbp
    cmp %r8, %rbp             # nm
    jl .L2_k
    lea (%r13,%rcx,8), %r13   # r13 += nl*8
    inc %rbx
    cmp %rsi, %rbx            # nj
    jl .L2_i

    ############################################################
    # Multiplication 3: G = E * F
    # p = ni (rdi), r = nj (rsi), q = nl (rcx)
    # X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
    ############################################################
    mov %r9, %r14             # Y = E
    mov 72(%rsp), %r12        # Z = F
    mov 96(%rsp), %r13        # X = G
    mov %rcx, %r10
    and $~3, %r10             # r10 = nl & -4
    xor %rbx, %rbx            # i = 0
.L3_i:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.L3_zero_vec:
    cmp %r10, %rax
    jge .L3_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    add $4, %rax
    jmp .L3_zero_vec
.L3_zero_scalar:
    cmp %rcx, %rax
    jge .L3_zero_done
    vmovsd %xmm0, (%r13,%rax,8)
    inc %rax
    jmp .L3_zero_scalar
.L3_zero_done:
    mov %r12, %r15
    xor %rbp, %rbp
.L3_k:
    vbroadcastsd (%r14), %ymm0
    xor %rax, %rax
.L3_j_vec:
    cmp %r10, %rax
    jge .L3_j_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add $4, %rax
    jmp .L3_j_vec
.L3_j_scalar:
    cmp %rcx, %rax
    jge .L3_j_done
    vmovsd (%r13,%rax,8), %xmm1
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    jmp .L3_j_scalar
.L3_j_done:
    add $8, %r14
    lea (%r15,%rcx,8), %r15   # r15 += nl*8
    inc %rbp
    cmp %rsi, %rbp            # nj
    jl .L3_k
    lea (%r13,%rcx,8), %r13   # r13 += nl*8
    inc %rbx
    cmp %rdi, %rbx            # ni
    jl .L3_i

    # Epilogue
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
