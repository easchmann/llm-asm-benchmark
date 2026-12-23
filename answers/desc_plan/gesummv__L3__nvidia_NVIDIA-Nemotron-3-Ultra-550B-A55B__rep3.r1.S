.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx                    # Save A
    pushq   %rbp                    # Save B
    pushq   %r12                    # Save n
    pushq   %r13                    # Save x
    pushq   %r14                    # Save tmp
    pushq   %r15                    # Save y
    # Stack: 6*8 = 48 bytes. RSP % 16 == 8 (aligned for no calls)

    # Register assignment (System V ABI):
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y
    # Callee-saved registers we use:
    #   RBX = A (base)
    #   RBP = B (base)
    #   R12 = n
    #   R13 = x (base)
    #   R14 = tmp (base)
    #   R15 = y (base)
    # Caller-saved working registers:
    #   R10 = stride (n * 8)
    #   R11 = outer loop index i
    #   RAX = current row pointer
    #   RCX = vector loop counter
    #   RDX = inner loop index j
    #   XMM0 = alpha, XMM1 = beta
    #   YMM2 = vector accumulator (4 doubles)
    #   YMM3 = matrix load temporary
    #   YMM4 = x load temporary
    #   XMM6 = scalar remainder accumulator
    #   XMM7 = reduction temporary

    movq    %rsi, %rbx              # RBX = A
    movq    %rdx, %rbp              # RBP = B
    movq    %rdi, %r12              # R12 = n
    movq    %r8, %r13               # R13 = x
    movq    %rcx, %r14              # R14 = tmp
    movq    %r9, %r15               # R15 = y

    movq    %r12, %r10              # Compute stride = n * 8
    salq    $3, %r10                # R10 = stride

    # ============================================================
    # First pass: tmp = alpha * A * x
    # ============================================================
    movq    %rbx, %rax              # Row pointer = A
    xorq    %r11, %r11              # i = 0

.Louter_A:
    vxorpd  %ymm2, %ymm2, %ymm2     # Vector accumulator = 0
    vxorpd  %xmm6, %xmm6, %xmm6     # Scalar remainder accumulator = 0

    # Vectorized inner loop (4 doubles per iteration)
    movq    %r12, %rcx              # n
    shrq    $2, %rcx                # RCX = n / 4
    xorq    %rdx, %rdx              # j = 0
    testq   %rcx, %rcx
    jz      .Lscalar_A              # Skip if n < 4

.Lvec_A:
    vmovupd (%rax,%rdx,8), %ymm3    # Load A[i][j..j+3]
    vmovupd (%r13,%rdx,8), %ymm4    # Load x[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm3     # Multiply
    vaddpd  %ymm3, %ymm2, %ymm2     # Accumulate
    addq    $4, %rdx                # j += 4
    decq    %rcx
    jnz     .Lvec_A

.Lscalar_A:
    # Scalar remainder loop
    cmpq    %rdx, %r12              # Compare j with n
    jae     .Lreduce_A              # If j >= n, skip

.Lsloop_A:
    vmovsd  (%rax,%rdx,8), %xmm4    # Load A[i][j]
    vmovsd  (%r13,%rdx,8), %xmm5    # Load x[j]
    vmulsd  %xmm5, %xmm4, %xmm4     # Multiply
    vaddsd  %xmm4, %xmm6, %xmm6     # Accumulate scalar remainder
    incq    %rdx
    cmpq    %rdx, %r12
    jb      .Lsloop_A

.Lreduce_A:
    # Horizontal reduction of YMM2 (4 doubles) -> XMM2 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm7   # High 128 bits -> xmm7
    vextractf128 $0, %ymm2, %xmm2   # Low 128 bits  -> xmm2
    vaddpd  %xmm7, %xmm2, %xmm2     # Add high to low (xmm2 = [d3+d1, d2+d0])
    vhaddpd %xmm2, %xmm2, %xmm2     # Horizontal add -> low 64 = sum of 4
    vaddsd  %xmm6, %xmm2, %xmm2     # Add scalar remainder

    # Scale by alpha and store to tmp
    vmulsd  %xmm0, %xmm2, %xmm2     # Multiply by alpha
    vmovsd  %xmm2, (%r14,%r11,8)    # tmp[i] = result

    # Next row
    addq    %r10, %rax              # Row pointer += stride
    incq    %r11                    # i++
    cmpq    %r11, %r12
    jne     .Louter_A

    # ============================================================
    # Second pass: y = beta * B * x + tmp
    # ============================================================
    movq    %rbp, %rax              # Row pointer = B
    xorq    %r11, %r11              # i = 0

.Louter_B:
    vxorpd  %ymm2, %ymm2, %ymm2     # Vector accumulator = 0
    vxorpd  %xmm6, %xmm6, %xmm6     # Scalar remainder accumulator = 0

    # Vectorized inner loop
    movq    %r12, %rcx              # n
    shrq    $2, %rcx                # RCX = n / 4
    xorq    %rdx, %rdx              # j = 0
    testq   %rcx, %rcx
    jz      .Lscalar_B

.Lvec_B:
    vmovupd (%rax,%rdx,8), %ymm3    # Load B[i][j..j+3]
    vmovupd (%r13,%rdx,8), %ymm4    # Load x[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm3     # Multiply
    vaddpd  %ymm3, %ymm2, %ymm2     # Accumulate
    addq    $4, %rdx
    decq    %rcx
    jnz     .Lvec_B

.Lscalar_B:
    cmpq    %rdx, %r12
    jae     .Lreduce_B

.Lsloop_B:
    vmovsd  (%rax,%rdx,8), %xmm4
    vmovsd  (%r13,%rdx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    incq    %rdx
    cmpq    %rdx, %r12
    jb      .Lsloop_B

.Lreduce_B:
    vextractf128 $1, %ymm2, %xmm7
    vextractf128 $0, %ymm2, %xmm2
    vaddpd  %xmm7, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2

    # Scale by beta, add tmp[i], store to y
    vmulsd  %xmm1, %xmm2, %xmm2             # Multiply by beta
    vaddsd  (%r14,%r11,8), %xmm2, %xmm2     # Add tmp[i]
    vmovsd  %xmm2, (%r15,%r11,8)            # y[i] = result

    # Next row
    addq    %r10, %rax
    incq    %r11
    cmpq    %r11, %r12
    jne     .Louter_B

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
