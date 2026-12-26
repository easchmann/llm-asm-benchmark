    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into registers we control
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8, %rbx           # q
    movq    %r9, %rbp           # p
    movq    56(%rsp), %rdi      # r (7th argument on stack)

    # Zero s[0..m-1]
    xorq    %rax, %rax
.Lzero_s:
    cmpq    %r12, %rax
    jge     .Lzero_s_done
    movq    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_s
.Lzero_s_done:

    # Zero q[0..n-1]
    xorq    %rax, %rax
.Lzero_q:
    cmpq    %r13, %rax
    jge     .Lzero_q_done
    movq    $0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lzero_q
.Lzero_q_done:

    # Main loop over rows i = 0..n-1
    xorq    %r9, %r9            # i = 0
.Lrow_loop:
    cmpq    %r13, %r9
    jge     .Lrow_done

    # Compute pointer to row i: A + i*m
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r10 # r10 = &A[i*m]

    # Load r[i] and broadcast to 4 doubles
    vmovsd  (%rdi,%r9,8), %xmm2
    vbroadcastsd %xmm2, %ymm0

    # Initialize accumulator for q_i (sum over columns)
    vxorpd  %ymm1, %ymm1, %ymm1

    # Set pointers for the column loop (p and s)
    movq    %rbp, %r11          # p
    movq    %r15, %rsi          # s

    # Number of 4‑element chunks: m/4
    movq    %r12, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lchunks_done

    # Loop over chunks of 4
    xorq    %r8, %r8            # chunk index
.Lchunk_loop:
    cmpq    %rcx, %r8
    jge     .Lchunks_done

    vmovupd (%r10), %ymm3       # A[i][j..j+3]
    vmovupd (%r11), %ymm4       # p[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm5 # A*p
    vaddpd  %ymm5, %ymm1, %ymm1 # accumulate q_i

    # Update s[j..j+3] += r[i] * A[i][j..j+3]
    vmovupd (%rsi), %ymm6
    vmulpd  %ymm3, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi)

    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rsi
    incq    %r8
    jmp     .Lchunk_loop

.Lchunks_done:
    # Reduce 4 accumulator values to one scalar in xmm5
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1 # [s0+s2, s1+s3]
    vhaddpd %xmm1, %xmm1, %xmm5 # xmm5[0] = total

    # Handle remainder m%4
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lrem_done

.Lrem_loop:
    vmovsd  (%r10), %xmm3       # A_j
    vmovsd  (%r11), %xmm4       # p_j
    vmulsd  %xmm4, %xmm3, %xmm6 # A_j * p_j
    vaddsd  %xmm6, %xmm5, %xmm5 # accumulate q_i

    # s_j += r_i * A_j
    vmulsd  %xmm3, %xmm0, %xmm6 # r_i * A_j
    vaddsd  (%rsi), %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi)

    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lrem_loop

.Lrem_done:
    # Store q[i]
    vmovsd  %xmm5, (%rbx,%r9,8)

    incq    %r9
    jmp     .Lrow_loop

.Lrow_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
