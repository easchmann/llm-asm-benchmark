.section .text
.globl mvt
.type mvt, @function

mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to preserved registers
    movq    %rdi, %r11          # n
    movq    %rsi, %r14          # x1
    movq    %rdx, %r15          # x2
    movq    %rcx, %r12          # y_1
    movq    %r8,  %rbx          # y_2
    movq    %r9,  %r13          # A

    # Compute n_vec = n & ~3 (largest multiple of 4 <= n)
    movq    %r11, %rcx
    andq    $-4, %rcx           # %rcx = n_vec

    # ============================================================
    # Part 1: x1 += A * y_1
    # ============================================================
    xorq    %r10, %r10          # i = 0

x1_outer_loop:
    # row pointer = A + i * n * 8
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r9  # %r9 = row_i

    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3 # scalar remainder accumulator = 0
    xorq    %r8, %r8            # j = 0

    # Vectorized inner loop (step 4)
x1_vec_loop:
    cmpq    %rcx, %r8
    jge     x1_vec_loop_end
    vmovupd (%r12,%r8,8), %ymm1       # load 4 elements of y_1
    vmovupd (%r9,%r8,8), %ymm2        # load 4 elements of row_i
    vmulpd  %ymm2, %ymm1, %ymm1       # multiply
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %r8
    jmp     x1_vec_loop
x1_vec_loop_end:

    # Scalar remainder loop
x1_scalar_loop:
    cmpq    %r11, %r8
    jge     x1_scalar_loop_end
    vmovsd  (%r12,%r8,8), %xmm1
    vmovsd  (%r9,%r8,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %r8
    jmp     x1_scalar_loop
x1_scalar_loop_end:

    # Horizontal sum of vector accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # sum in low 64 bits of %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0       # add scalar remainder

    # Add to x1[i]
    vmovsd  (%r14,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%r10,8)

    incq    %r10
    cmpq    %r11, %r10
    jl      x1_outer_loop

    # ============================================================
    # Part 2: x2 += A^T * y_2
    # ============================================================
    xorq    %r10, %r10          # i = 0

x2_outer_loop:
    # row pointer = A + i * n * 8
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r9  # %r9 = row_i

    # Broadcast y_2[i] to all lanes of %ymm4
    vmovsd  (%rbx,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    xorq    %r8, %r8            # j = 0

    # Vectorized inner loop (step 4)
x2_vec_loop:
    cmpq    %rcx, %r8
    jge     x2_vec_loop_end
    vmovupd (%r15,%r8,8), %ymm0       # load x2[j:j+3]
    vmovupd (%r9,%r8,8), %ymm1        # load row_i[j:j+3]
    vmulpd  %ymm4, %ymm1, %ymm1       # row * y_2[i]
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate into x2
    vmovupd %ymm0, (%r15,%r8,8)       # store back
    addq    $4, %r8
    jmp     x2_vec_loop
x2_vec_loop_end:

    # Scalar remainder loop
x2_scalar_loop:
    cmpq    %r11, %r8
    jge     x2_scalar_loop_end
    vmovsd  (%r15,%r8,8), %xmm0
    vmovsd  (%r9,%r8,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1       # multiply by y_2[i] (low lane of %xmm4)
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)
    incq    %r8
    jmp     x2_scalar_loop
x2_scalar_loop_end:

    incq    %r10
    cmpq    %r11, %r10
    jl      x2_outer_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
