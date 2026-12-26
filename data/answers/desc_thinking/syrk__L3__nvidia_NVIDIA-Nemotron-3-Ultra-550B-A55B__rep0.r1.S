.section .text
.globl syrk
.type syrk, @function
syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # m
    movq    %rdx, %r14        # C
    movq    %rcx, %r15        # A

    # Broadcast alpha to YMM2 (available if needed)
    vbroadcastsd %xmm0, %ymm2

    # Compute m_vec = m & ~3 (largest multiple of 4 <= m)
    movq    %r13, %r10
    andq    $-4, %r10

    # Outer loop: i from 0 to n-1
    xorq    %rbx, %rbx        # i = 0
.L_outer:
    cmpq    %rbx, %r12
    jge     .L_outer_end

    # row_i = A + i * m * 8
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r8

    # base_C_i = C + i * n * 8
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r9

    # Inner loop: j from 0 to i
    xorq    %rbp, %rbp        # j = 0
.L_inner:
    cmpq    %rbx, %rbp        # compare i (rbx) and j (rbp)
    jg      .L_inner_end      # if j > i, exit inner loop

    # row_j = A + j * m * 8
    movq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r11

    # C_addr = base_C_i + j * 8
    leaq    (%r9,%rbp,8), %rax

    # Vectorized dot product
    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator = 0
    xorq    %rcx, %rcx            # k = 0
.L_vec_loop:
    cmpq    %rcx, %r10
    jge     .L_vec_loop_end

    vmovupd (%r8,%rcx,8), %ymm5   # load 4 doubles from A[i]
    vmovupd (%r11,%rcx,8), %ymm6  # load 4 doubles from A[j]
    vmulpd  %ymm6, %ymm5, %ymm5   # multiply
    vaddpd  %ymm5, %ymm4, %ymm4   # accumulate
    addq    $4, %rcx
    jmp     .L_vec_loop
.L_vec_loop_end:

    # Horizontal sum of ymm4 -> xmm4 (low 64 bits)
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4   # sum in low 64 bits of xmm4

    # Scalar remainder loop
    movq    %r10, %rcx            # k = m_vec
.L_scalar_loop:
    cmpq    %rcx, %r13
    jge     .L_scalar_loop_end

    vmovsd  (%r8,%rcx,8), %xmm5
    vmovsd  (%r11,%rcx,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rcx
    jmp     .L_scalar_loop
.L_scalar_loop_end:

    # xmm4 now holds dot product
    vmulsd  %xmm0, %xmm4, %xmm4   # dot * alpha

    # Load C[i][j], compute beta*C + alpha*dot
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5   # C * beta
    vaddsd  %xmm5, %xmm4, %xmm4   # result

    # Store back
    vmovsd  %xmm4, (%rax)

    # Next j
    incq    %rbp
    jmp     .L_inner
.L_inner_end:

    # Next i
    incq    %rbx
    jmp     .L_outer
.L_outer_end:

    # Clean up upper YMM state to avoid AVX-SSE transition penalty
    vzeroupper

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
