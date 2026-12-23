.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)

# System V AMD64: arguments in rdi, rsi, rdx, rcx, r8 (alpha), r9 (beta), then on stack: tmp, A, B, C, D

mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp                    # alignment

    # Save arguments
    mov    %rdi, %r12                  # ni
    mov    %rsi, %r13                  # nj
    mov    %rdx, %r14                  # nk
    mov    %rcx, %r15                  # nl

    movsd  %xmm0, -8(%rbp)             # alpha
    movsd  %xmm1, -16(%rbp)            # beta

    # Load pointer arguments from stack
    mov    16(%rbp), %rax              # tmp
    mov    24(%rbp), %rbx              # A
    mov    32(%rbp), %rcx              # B
    mov    40(%rbp), %rdx              # C
    mov    48(%rbp), %rsi              # D

    # Also store them
    mov    %rax, -24(%rbp)             # tmp_ptr
    mov    %rbx, -32(%rbp)             # A_ptr
    mov    %rcx, -40(%rbp)             # B_ptr
    mov    %rdx, -48(%rbp)             # C_ptr
    mov    %rsi, -56(%rbp)             # D_ptr

    # First loop: compute tmp[i*nj + j] = sum_k alpha * A[i*nk + k] * B[k*nj + j]
    movsd  -8(%rbp), %xmm15            # alpha
    vbroadcastsd %xmm15, %ymm10        # ymm10 = [alpha, alpha, alpha, alpha]

    xor    %r8, %r8                    # i = 0
.L1_i:
    cmp    %r12, %r8
    jge    .L1_end

    xor    %r9, %r9                    # j = 0
.L1_j:
    cmp    %r13, %r9
    jge    .L1_j_end

    # tmp[i*nj+j] = 0.0
    mov    %r8, %rax
    imul   %r13, %rax
    add    %r9, %rax
    mov    -24(%rbp), %rcx
    movq   $0, (%rcx,%rax,8)

    xor    %r10, %r10                  # k = 0
    vxorpd %ymm0, %ymm0, %ymm0         # accumulator (4 doubles)

.L1_k:
    cmp    %r14, %r10
    jge    .L1_k_end

    # Check if we can process 4 at a time for B-column j
    # Actually, standard approach: process scalar for simplicity, but the instructions allow AVX
    # We'll process scalar to avoid complexity with row-major and non-vectorizable inner loop
    # A[i*nk + k]
    mov    %r8, %rax
    imul   %r14, %rax
    add    %r10, %rax
    mov    -32(%rbp), %rcx
    movsd  (%rcx,%rax,8), %xmm1
    # B[k*nj + j]
    mov    %r10, %rax
    imul   %r13, %rax
    add    %r9, %rax
    mov    -40(%rbp), %rcx
    movsd  (%rcx,%rax,8), %xmm2

    # tmp += alpha * A * B
    vmulsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc    %r10
    jmp    .L1_k
.L1_k_end:
    # store sum (only lower 64 bits are valid)
    mov    %r8, %rax
    imul   %r13, %rax
    add    %r9, %rax
    mov    -24(%rbp), %rcx
    movsd  %xmm0, (%rcx,%rax,8)

    inc    %r9
    jmp    .L1_j
.L1_j_end:
    inc    %r8
    jmp    .L1_i
.L1_end:

    # Second loop: D[i*nl + j] = beta * D[i*nl+j] + sum_k tmp[i*nj + k] * C[k*nl + j]
    movsd  -16(%rbp), %xmm15           # beta

    xor    %r8, %r8                    # i = 0
.L2_i:
    cmp    %r12, %r8
    jge    .L2_end

    xor    %r9, %r9                    # j = 0
.L2_j:
    cmp    %r15, %r9
    jge    .L2_j_end

    # D[i*nl + j] index
    mov    %r8, %rax
    imul   %r15, %rax
    add    %r9, %rax
    mov    -56(%rbp), %rcx
    # multiply by beta
    movsd  (%rcx,%rax,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0

    # sum over k: tmp[i*nj + k] * C[k*nl + j]
    xor    %r10, %r10                  # k = 0
.L2_k:
    cmp    %r13, %r10
    jge    .L2_k_end

    # tmp[i*nj + k]
    mov    %r8, %rax
    imul   %r13, %rax
    add    %r10, %rax
    mov    -24(%rbp), %rcx
    movsd  (%rcx,%rax,8), %xmm2

    # C[k*nl + j]
    mov    %r10, %rax
    imul   %r15, %rax
    add    %r9, %rax
    mov    -48(%rbp), %rcx
    movsd  (%rcx,%rax,8), %xmm3

    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    inc    %r10
    jmp    .L2_k
.L2_k_end:

    # store result
    mov    %r8, %rax
    imul   %r15, %rax
    add    %r9, %rax
    mov    -56(%rbp), %rcx
    movsd  %xmm0, (%rcx,%rax,8)

    inc    %r9
    jmp    .L2_j
.L2_j_end:
    inc    %r8
    jmp    .L2_i
.L2_end:

    # Epilogue
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
