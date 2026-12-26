.section .text
.globl bicg
.type bicg, @function
.p2align 4
bicg:
    # Save callee-saved registers
    pushq   %r12
    pushq   %r13

    # Load 7th argument (r) from stack (offset 24 due to two pushes)
    movq    24(%rsp), %r10          # r pointer

    # Zero initialize s (m elements)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    movq    %rdi, %rax              # m
    shrq    $2, %rax                # m/4
    xorq    %r12, %r12              # index = 0
    testq   %rax, %rax
    jz      .Lzero_rem
.Lzero_vec:
    vmovupd %ymm0, (%rcx,%r12,8)    # store 4 zeros to s
    addq    $4, %r12
    decq    %rax
    jnz     .Lzero_vec
.Lzero_rem:
    movq    %rdi, %rax
    andq    $3, %rax                # remainder
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r12,8)
    incq    %r12
    decq    %rax
    jnz     .Lzero_scalar
.Lzero_done:

    # Outer loop over i (0 .. n-1)
    xorq    %r11, %r11              # i = 0
    testq   %rsi, %rsi              # n
    jle     .Lend_i

.Lloop_i:
    # row_ptr = A + i*m*8
    movq    %rdi, %rax              # m
    imulq   %r11, %rax              # i*m
    leaq    (%rdx,%rax,8), %r12     # row_ptr

    # Load r_i and broadcast to ymm0
    vmovsd  (%r10,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = [r_i, r_i, r_i, r_i]

    # q_i vector accumulator (4 partial sums)
    vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = 0

    # Inner loop over j in chunks of 4
    xorq    %r13, %r13              # j = 0
    movq    %rdi, %rax              # m
    shrq    $2, %rax                # m/4
    testq   %rax, %rax
    jz      .Lremainder_j

.Lvector_j:
    # Load A chunk (4 doubles)
    vmovupd (%r12,%r13,8), %ymm2
    # Load p chunk
    vmovupd (%r9,%r13,8), %ymm3
    # Load s chunk
    vmovupd (%rcx,%r13,8), %ymm4

    # q_i += A * p
    vfmadd231pd %ymm3, %ymm2, %ymm1

    # s += A * r_i
    vfmadd231pd %ymm0, %ymm2, %ymm4

    # Store s chunk
    vmovupd %ymm4, (%rcx,%r13,8)

    addq    $4, %r13
    decq    %rax
    jnz     .Lvector_j

.Lremainder_j:
    # Reduce ymm1 (4 partial sums) to scalar in xmm6
    vextractf128 $1, %ymm1, %xmm7
    vaddpd  %xmm7, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm6            # q_i scalar (fix: use vmovapd for reg-reg)

    # Handle remaining elements (m % 4)
    movq    %rdi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lstore_q

    # Scalar remainder loop (use r13 as index)
.Lscalar_j:
    vmovsd  (%r12,%r13,8), %xmm2    # A_ij
    vmovsd  (%r9,%r13,8), %xmm3     # p_j
    vmovsd  (%rcx,%r13,8), %xmm4    # s_j

    # q_i += A_ij * p_j
    vmulsd  %xmm2, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6

    # s_j += A_ij * r_i
    vmulsd  %xmm2, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  %xmm4, (%rcx,%r13,8)

    incq    %r13
    decq    %rax
    jnz     .Lscalar_j

.Lstore_q:
    vmovsd  %xmm6, (%r8,%r11,8)     # store q[i]

.Lnext_i:
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Lloop_i

.Lend_i:
    vzeroupper
    popq    %r13
    popq    %r12
    ret

.size bicg, .-bicg
