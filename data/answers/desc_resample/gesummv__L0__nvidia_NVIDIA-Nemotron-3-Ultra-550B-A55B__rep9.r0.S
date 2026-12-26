.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # Move arguments to callee-saved registers
    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # A
    movq    %rdx, %r14        # B
    movq    %rcx, %r15        # tmp
    movq    %r8,  %rbp        # x
    movq    %r9,  %rbx        # y

    # Save alpha and beta in XMM registers (caller-saved, but we keep them)
    vmovsd  %xmm0, %xmm2      # alpha
    vmovsd  %xmm1, %xmm3      # beta

    # Precompute n_vec = n & -4 (largest multiple of 4 <= n)
    movq    %r12, %r9
    andq    $-4, %r9

    # Row stride in bytes: n * 8
    movq    %r12, %rax
    shlq    $3, %rax

    # Row pointers for A and B
    movq    %r13, %r10        # rowA = A
    movq    %r14, %r11        # rowB = B

    xorq    %rdi, %rdi        # i = 0

.Louter:
    cmpq    %r12, %rdi
    jge     .Lend_outer

    # Zero vector accumulators for A*x and B*x
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    xorq    %r8, %r8          # j = 0

.Linner_vec:
    cmpq    %r9, %r8
    jge     .Linner_scalar

    # Load 4 doubles from A, B, and x
    vmovupd (%r10,%r8,8), %ymm0
    vmovupd (%r11,%r8,8), %ymm1
    vmovupd (%rbp,%r8,8), %ymm6

    # Multiply and accumulate
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5

    addq    $4, %r8
    jmp     .Linner_vec

.Linner_scalar:
    # Horizontal reduction of YMM4 -> XMM4 (sum of 4 doubles)
    vextractf128 $1, %ymm4, %xmm6
    vaddpd   %xmm6, %xmm4, %xmm4
    vhaddpd  %xmm4, %xmm4, %xmm4

    # Horizontal reduction of YMM5 -> XMM5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd   %xmm6, %xmm5, %xmm5
    vhaddpd  %xmm5, %xmm5, %xmm5

    # Scalar remainder loop
.Lscalar_loop:
    cmpq    %r12, %r8
    jge     .Linner_done

    vmovsd  (%r10,%r8,8), %xmm0
    vmovsd  (%r11,%r8,8), %xmm1
    vmovsd  (%rbp,%r8,8), %xmm6

    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm1, %xmm5, %xmm5

    incq    %r8
    jmp     .Lscalar_loop

.Linner_done:
    # Store tmp[i] = sumA
    vmovsd  %xmm4, (%r15,%rdi,8)

    # y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm2, %xmm4, %xmm4     # alpha * sumA
    vmulsd  %xmm3, %xmm5, %xmm5     # beta * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rdi,8)

    # Advance to next row
    incq    %rdi
    addq    %rax, %r10
    addq    %rax, %r11
    jmp     .Louter

.Lend_outer:
    # Restore callee-saved registers
    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbp
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size gesummv, .-gesummv
