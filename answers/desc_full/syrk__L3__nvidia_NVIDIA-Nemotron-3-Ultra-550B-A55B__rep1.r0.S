.text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers and allocate stack space
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp                 # 16 for alpha/beta, 32 for scalar acc, 8 for m_vector, 8 padding

    # Save alpha, beta
    movsd   %xmm0, 0(%rsp)            # alpha
    movsd   %xmm1, 8(%rsp)            # beta

    # Compute m_vector = m & -4 (largest multiple of 4 <= m)
    mov     %rsi, %rax
    and     $-4, %rax
    mov     %rax, 48(%rsp)            # store m_vector

    # Registers:
    # %rdi = n, %rsi = m, %rdx = C, %rcx = A
    # %r8  = i, %r9 = j_base, %r10 = k, %r11 = C_i_base, %r12 = A_i_base
    # %r13 = A_j0_base, %r14 = A_j1_base, %r15 = A_j2_base, %rbx = A_j3_base
    # %rbp = j_count (partial block)

    xor     %r8, %r8                  # i = 0

.loop_i:
    cmp     %r8, %rdi                 # i < n ?
    jge     .end_i

    # Compute C_i_base = C + i*n*8
    mov     %r8, %rax
    imul    %rdi, %rax                # i*n
    lea     (%rdx, %rax, 8), %r11     # C_i_base

    # Compute A_i_base = A + i*m*8
    mov     %r8, %rax
    imul    %rsi, %rax                # i*m
    lea     (%rcx, %rax, 8), %r12     # A_i_base

    xor     %r9, %r9                  # j_base = 0

.loop_j_base:
    cmp     %r9, %r8                  # j_base <= i ?
    jg      .end_j_base

    # Check if we have a full block of 4 (j_base+3 <= i)
    lea     3(%r9), %rax
    cmp     %rax, %r8
    jl      .partial_block            # not a full block

    # ---- FULL BLOCK (4 j's) ----
    # Precompute A_j bases
    mov     %r9, %rax
    imul    %rsi, %rax
    lea     (%rcx, %rax, 8), %r13     # A_j0_base

    lea     1(%r9), %rax
    imul    %rsi, %rax
    lea     (%rcx, %rax, 8), %r14     # A_j1_base

    lea     2(%r9), %rax
    imul    %rsi, %rax
    lea     (%rcx, %rax, 8), %r15     # A_j2_base

    lea     3(%r9), %rax
    imul    %rsi, %rax
    lea     (%rcx, %rax, 8), %rbx     # A_j3_base

    # Zero vector accumulators (YMM2-YMM5)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    # Zero scalar accumulators on stack (for remainder k)
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   %xmm0, 24(%rsp)
    movsd   %xmm0, 32(%rsp)
    movsd   %xmm0, 40(%rsp)

    # Vectorized k loop (step 4)
    xor     %r10, %r10                # k = 0
    mov     48(%rsp), %rax            # m_vector

.loop_k_vec_full:
    cmp     %rax, %r10
    jge     .end_k_vec_full

    vmovupd (%r12, %r10, 8), %ymm1    # load A_i[k:k+4]

    # j0
    vmovupd (%r13, %r10, 8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # j1
    vmovupd (%r14, %r10, 8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    # j2
    vmovupd (%r15, %r10, 8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    # j3
    vmovupd (%rbx, %r10, 8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5

    add     $4, %r10
    jmp     .loop_k_vec_full

.end_k_vec_full:
    # Scalar remainder k loop
    mov     %rsi, %rax                # m
    # %r10 already holds current k (multiple of 4)

.loop_k_scalar_full:
    cmp     %rax, %r10
    jge     .end_k_scalar_full

    vmovsd  (%r12, %r10, 8), %xmm0    # A_i[k]

    vmovsd  (%r13, %r10, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    addsd   %xmm1, 16(%rsp)

    vmovsd  (%r14, %r10, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    addsd   %xmm1, 24(%rsp)

    vmovsd  (%r15, %r10, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    addsd   %xmm1, 32(%rsp)

    vmovsd  (%rbx, %r10, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    addsd   %xmm1, 40(%rsp)

    add     $1, %r10
    jmp     .loop_k_scalar_full

.end_k_scalar_full:
    # Horizontal reduction and store for j0..j3
    # Uses %xmm1 as temporary for high 128 bits, %xmm0 for C value

    # j0 (YMM2 -> XMM2)
    vextractf128 $1, %ymm2, %xmm1
    vaddpd       %xmm2, %xmm2, %xmm1
    vhaddpd      %xmm2, %xmm2, %xmm2
    vmovhlps     %xmm2, %xmm2, %xmm1
    vaddsd       %xmm2, %xmm2, %xmm1
    addsd        16(%rsp), %xmm2
    vmovsd       (%r11, %r9, 8), %xmm0
    mulsd        8(%rsp), %xmm0       # beta * C
    mulsd        0(%rsp), %xmm2       # alpha * dot
    addsd        %xmm2, %xmm0
    vmovsd       %xmm0, (%r11, %r9, 8)

    # j1 (YMM3 -> XMM3)
    vextractf128 $1, %ymm3, %xmm1
    vaddpd       %xmm3, %xmm3, %xmm1
    vhaddpd      %xmm3, %xmm3, %xmm3
    vmovhlps     %xmm3, %xmm3, %xmm1
    vaddsd       %xmm3, %xmm3, %xmm1
    addsd        24(%rsp), %xmm3
    vmovsd       8(%r11, %r9, 8), %xmm0
    mulsd        8(%rsp), %xmm0
    mulsd        0(%rsp), %xmm3
    addsd        %xmm3, %xmm0
    vmovsd       %xmm0, 8(%r11, %r9, 8)

    # j2 (YMM4 -> XMM4)
    vextractf128 $1, %ymm4, %xmm1
    vaddpd       %xmm4, %xmm4, %xmm1
    vhaddpd      %xmm4, %xmm4, %xmm4
    vmovhlps     %xmm4, %xmm4, %xmm1
    vaddsd       %xmm4, %xmm4, %xmm1
    addsd        32(%rsp), %xmm4
    vmovsd       16(%r11, %r9, 8), %xmm0
    mulsd        8(%rsp), %xmm0
    mulsd        0(%rsp), %xmm4
    addsd        %xmm4, %xmm0
    vmovsd       %xmm0, 16(%r11, %r9, 8)

    # j3 (YMM5 -> XMM5)
    vextractf128 $1, %ymm5, %xmm1
    vaddpd       %xmm5, %xmm5, %xmm1
    vhaddpd      %xmm5, %xmm5, %xmm5
    vmovhlps     %xmm5, %xmm5, %xmm1
    vaddsd       %xmm5, %xmm5, %xmm1
    addsd        40(%rsp), %xmm5
    vmovsd       24(%r11, %r9, 8), %xmm0
    mulsd        8(%rsp), %xmm0
    mulsd        0(%rsp), %xmm5
    addsd        %xmm5, %xmm0
    vmovsd       %xmm0, 24(%r11, %r9, 8)

    add     $4, %r9                   # next block
    jmp     .loop_j_base

.partial_block:
    # Partial block at the end of row (1, 2, or 3 j's)
    # j_count = i - j_base + 1
    mov     %r8, %rax
    sub     %r9, %rax
    inc     %rax
    mov     %rax, %rbp                # save j_count in %rbp

    # Zero scalar accumulators in XMM2, XMM3, XMM4
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4

    # Precompute A_j bases for up to 3 j's
    mov     %r9, %rax
    imul    %rsi, %rax
    lea     (%rcx, %rax, 8), %r13     # A_j0_base

    lea     1(%r9), %rax
    imul    %rsi, %rax
    lea     (%rcx, %rax, 8), %r14     # A_j1_base

    lea     2(%r9), %rax
    imul    %rsi, %rax
    lea     (%rcx, %rax, 8), %r15     # A_j2_base

    # Scalar k loop
    xor     %r10, %r10                # k = 0
    mov     %rsi, %rax                # m

.loop_k_partial:
    cmp     %rax, %r10
    jge     .end_k_partial

    vmovsd  (%r12, %r10, 8), %xmm0    # A_i[k]

    # j0
    vmovsd  (%r13, %r10, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    addsd   %xmm1, %xmm2

    # j1 if count >= 2
    cmp     $2, %rbp
    jl      .skip_j1_partial
    vmovsd  (%r14, %r10, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    addsd   %xmm1, %xmm3
.skip_j1_partial:

    # j2 if count >= 3
    cmp     $3, %rbp
    jl      .skip_j2_partial
    vmovsd  (%r15, %r10, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    addsd   %xmm1, %xmm4
.skip_j2_partial:

    add     $1, %r10
    jmp     .loop_k_partial

.end_k_partial:
    # Store results for valid j's
    # j0
    vmovsd  (%r11, %r9, 8), %xmm0
    mulsd   8(%rsp), %xmm0            # beta * C
    mulsd   0(%rsp), %xmm2            # alpha * dot
    addsd   %xmm2, %xmm0
    vmovsd  %xmm0, (%r11, %r9, 8)

    cmp     $2, %rbp
    jl      .partial_done

    # j1
    vmovsd  8(%r11, %r9, 8), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   0(%rsp), %xmm3
    addsd   %xmm3, %xmm0
    vmovsd  %xmm0, 8(%r11, %r9, 8)

    cmp     $3, %rbp
    jl      .partial_done

    # j2
    vmovsd  16(%r11, %r9, 8), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   0(%rsp), %xmm4
    addsd   %xmm4, %xmm0
    vmovsd  %xmm0, 16(%r11, %r9, 8)

.partial_done:
    # Partial block is the last block for this i
    jmp     .end_j_base

.end_j_base:
    add     $1, %r8
    jmp     .loop_i

.end_i:
    # Epilogue
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size syrk, .-syrk
