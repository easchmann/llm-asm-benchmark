.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved register r12 (used for m_div4)
    pushq   %r12

    # Compute m_div4 = m / 4 (number of full 4-element vectors)
    movq    %rsi, %r12
    shrq    $2, %r12

    # Broadcast alpha and beta to YMM registers for vector multiplication
    vbroadcastsd  %xmm0, %ymm2          # ymm2 = alpha
    vbroadcastsd  %xmm1, %ymm3          # ymm3 = beta (not used in vector part, but kept for consistency)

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

    # Compute base address of row i of A: A_i = A + i * m * 8
    movq    %r8, %rax
    imulq   %rsi, %rax                  # rax = i * m
    leaq    (%rcx,%rax,8), %r11         # r11 = A_i_base

    # Compute base address of row j of A: A_j = A + j * m * 8
    movq    %r9, %rax
    imulq   %rsi, %rax                  # rax = j * m
    # rax now holds A_j_base (will be used in vector and scalar loops)

    # Zero vector accumulator
    vxorpd  %ymm4, %ymm4, %ymm4

    # Vectorized loop over k (step 4)
    xorq    %r10, %r10                  # k_vec = 0
.loop_k_vec:
    cmpq    %r12, %r10
    jge     .end_k_vec

    vmovupd (%r11,%r10,32), %ymm5       # load 4 doubles from A_i
    vmovupd (%rax,%r10,32), %ymm6       # load 4 doubles from A_j
    vmulpd  %ymm6, %ymm5, %ymm5         # multiply
    vaddpd  %ymm5, %ymm4, %ymm4         # accumulate
    incq    %r10
    jmp     .loop_k_vec
.end_k_vec:

    # Horizontal sum of ymm4 -> scalar in xmm5
    vperm2f128  $1, %ymm4, %ymm4, %ymm5 # swap 128-bit halves
    vaddpd      %ymm5, %ymm4, %ymm4
    vhaddpd     %ymm4, %ymm4, %ymm4
    vmovsd      %xmm4, %xmm5            # xmm5 = dot product from vector part

    # Scalar remainder loop (k from m_div4*4 to m-1)
    leaq    (%r10,%r10,2), %r10         # r10 = r10 * 4 = m_div4 * 4
.loop_k_scalar:
    cmpq    %rsi, %r10
    jge     .end_k_scalar

    vmovsd  (%r11,%r10,8), %xmm6        # load A_i[k]
    vmulsd  (%rax,%r10,8), %xmm6, %xmm6 # multiply by A_j[k]
    vaddsd  %xmm6, %xmm5, %xmm5         # accumulate
    incq    %r10
    jmp     .loop_k_scalar
.end_k_scalar:

    # Compute address of C[i][j]: C + (i * n + j) * 8
    movq    %r8, %rax
    imulq   %rdi, %rax                  # rax = i * n
    addq    %r9, %rax                   # rax = i * n + j
    leaq    (%rdx,%rax,8), %rax         # rax = &C[i][j]

    # Load C[i][j], compute alpha*dot + beta*C, store back
    vmovsd  (%rax), %xmm6               # load C[i][j]
    mulsd   %xmm0, %xmm5                # xmm5 = alpha * dot
    mulsd   %xmm1, %xmm6                # xmm6 = beta * C[i][j]
    addsd   %xmm6, %xmm5                # xmm5 = alpha*dot + beta*C
    vmovsd  %xmm5, (%rax)               # store C[i][j]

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
    popq    %r12
    ret
.size syrk, .-syrk
