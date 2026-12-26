.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13

    # Compute m_vec_bytes = (m & -4) * 8  (byte limit for vector loop)
    movq    %rsi, %r12
    andq    $-4, %r12
    shlq    $3, %r12

    # Compute m_bytes = m * 8  (byte limit for scalar loop)
    movq    %rsi, %r13
    shlq    $3, %r13

    # Broadcast alpha to YMM register for vector multiplication
    vbroadcastsd  %xmm0, %ymm2

    # Outer loop over i (0 .. n-1)
    xorq    %r8, %r8                    # i = 0
.loop_i:
    cmpq    %rdi, %r8                   # compare i with n
    jge     .end_i

    # Middle loop over j (0 .. i)
    xorq    %r9, %r9                    # j = 0
.loop_j:
    cmpq    %r8, %r9                    # compare j with i
    jg      .end_j

    # Compute base address of row i of A: A_i = A + i * m_bytes
    movq    %r8, %rax
    imulq   %r13, %rax                  # rax = i * m_bytes
    addq    %rcx, %rax                  # rax = A_i_base
    movq    %rax, %r11                  # r11 = A_i_base

    # Compute base address of row j of A: A_j = A + j * m_bytes
    movq    %r9, %rax
    imulq   %r13, %rax                  # rax = j * m_bytes
    addq    %rcx, %rax                  # rax = A_j_base (keep in rax)

    # Zero vector accumulator
    vxorpd  %ymm4, %ymm4, %ymm4

    # Vectorized loop over k_bytes (step 32 bytes = 4 doubles)
    xorq    %r10, %r10                  # k_bytes = 0
.loop_k_vec:
    cmpq    %r12, %r10
    jge     .end_k_vec

    vmovupd (%r11, %r10), %ymm5         # load 4 doubles from A_i
    vmovupd (%rax, %r10), %ymm6         # load 4 doubles from A_j
    vmulpd  %ymm6, %ymm5, %ymm5         # multiply
    vaddpd  %ymm5, %ymm4, %ymm4         # accumulate
    addq    $32, %r10                   # advance by 32 bytes
    jmp     .loop_k_vec
.end_k_vec:

    # Horizontal sum of ymm4 -> scalar in xmm4 (low 64 bits)
    vextractf128 $1, %ymm4, %xmm5       # extract high 128 bits
    vaddpd      %xmm5, %xmm4, %xmm4     # add low and high halves
    vhaddpd     %xmm4, %xmm4, %xmm4     # hadd within xmm4 -> total sum in low 64 bits

    # Scalar remainder loop (k_bytes from m_vec_bytes to m_bytes-1)
.loop_k_scalar:
    cmpq    %r13, %r10
    jge     .end_k_scalar

    vmovsd  (%r11, %r10), %xmm5         # load A_i[k]
    vmulsd  (%rax, %r10), %xmm5, %xmm5  # multiply by A_j[k]
    vaddsd  %xmm5, %xmm4, %xmm4         # accumulate
    addq    $8, %r10                    # advance by 8 bytes
    jmp     .loop_k_scalar
.end_k_scalar:

    # Multiply dot product by alpha
    vmulsd  %xmm0, %xmm4, %xmm4

    # Compute address of C[i][j]: C + (i * n + j) * 8
    movq    %r8, %rax
    imulq   %rdi, %rax                  # rax = i * n
    addq    %r9, %rax                   # rax = i * n + j
    leaq    (%rdx, %rax, 8), %rax       # rax = &C[i][j]

    # Load C[i][j], compute alpha*dot + beta*C, store back
    vmovsd  (%rax), %xmm5               # load C[i][j]
    vmulsd  %xmm1, %xmm5, %xmm5         # xmm5 = beta * C[i][j]
    vaddsd  %xmm5, %xmm4, %xmm4         # xmm4 = alpha*dot + beta*C
    vmovsd  %xmm4, (%rax)               # store C[i][j]

    # Next j
    incq    %r9
    jmp     .loop_j
.end_j:

    # Next i
    incq    %r8
    jmp     .loop_i
.end_i:

    # Clean up
    vzeroupper
    popq    %r13
    popq    %r12
    ret
.size syrk, .-syrk
