.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # Arguments (System V AMD64 ABI):
    # RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
    movq    %rdi, %r12            # %r12 = n (callee-saved)
    movq    %r12, %r11
    andq    $-4, %r11             # %r11 = vector_limit = n & ~3

    # ------------------------------------------------------------
    # x1 += A * y_1
    # ------------------------------------------------------------
    xorq    %rax, %rax            # i = 0
.Lx1_outer_loop:
    cmpq    %rax, %r12
    jge     .Lx1_outer_done

    # Compute row pointer for A[i, :]
    movq    %rax, %rbx
    imulq   %r12, %rbx            # %rbx = i * n
    leaq    (%r9, %rbx, 8), %r10  # %r10 = A + i*n*8 (row_ptr)

    # Zero accumulator (YMM3)
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rbx, %rbx            # j = 0
    # Vectorized inner loop (4 doubles at a time)
.Lx1_vec_loop:
    cmpq    %rbx, %r11
    jge     .Lx1_vec_done

    vmovupd (%r10, %rbx, 8), %ymm0        # load A[i, j:j+3]
    vmovupd (%rcx, %rbx, 8), %ymm1        # load y_1[j:j+3]
    vmulpd  %ymm1, %ymm0, %ymm0           # multiply
    vaddpd  %ymm0, %ymm3, %ymm3           # accumulate
    addq    $4, %rbx
    jmp     .Lx1_vec_loop

.Lx1_vec_done:
    # Horizontal sum of YMM3 -> XMM3 (low 64 bits)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    # vhaddpd once is enough: xmm3 = [sum, sum]

    # Scalar remainder for j
    cmpq    %rbx, %r12
    jge     .Lx1_add_to_x1
.Lx1_scalar_loop:
    vmovsd  (%r10, %rbx, 8), %xmm0
    vmovsd  (%rcx, %rbx, 8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $1, %rbx
    cmpq    %rbx, %r12
    jl      .Lx1_scalar_loop

.Lx1_add_to_x1:
    # x1[i] += sum
    vmovsd  (%rsi, %rax, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)

    addq    $1, %rax
    jmp     .Lx1_outer_loop

.Lx1_outer_done:

    # ------------------------------------------------------------
    # x2 += A^T * y_2  (done as x2 += sum_j y_2[j] * A[j, :])
    # ------------------------------------------------------------
    xorq    %rbx, %rbx            # j = 0
.Lx2_outer_loop:
    cmpq    %rbx, %r12
    jge     .Lx2_outer_done

    # Broadcast y_2[j] to all lanes of YMM0
    vbroadcastsd (%r8, %rbx, 8), %ymm0

    # Compute row pointer for A[j, :]
    movq    %rbx, %rax
    imulq   %r12, %rax            # %rax = j * n
    leaq    (%r9, %rax, 8), %r10  # %r10 = A + j*n*8 (row_ptr)

    xorq    %rax, %rax            # i = 0
    # Vectorized inner loop over i (contiguous access to A and x2)
.Lx2_vec_loop:
    cmpq    %rax, %r11
    jge     .Lx2_vec_done

    vmovupd (%r10, %rax, 8), %ymm1        # load A[j, i:i+3]
    vmovupd (%rdx, %rax, 8), %ymm2        # load x2[i:i+3]
    vmulpd  %ymm0, %ymm1, %ymm1           # multiply by y_2[j]
    vaddpd  %ymm1, %ymm2, %ymm2           # add to x2
    vmovupd %ymm2, (%rdx, %rax, 8)        # store x2[i:i+3]
    addq    $4, %rax
    jmp     .Lx2_vec_loop

.Lx2_vec_done:
    # Scalar remainder for i
    cmpq    %rax, %r12
    jge     .Lx2_outer_next
.Lx2_scalar_loop:
    vmovsd  (%r10, %rax, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1           # %xmm0 low 64 bits = y_2[j]
    vaddsd  (%rdx, %rax, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx, %rax, 8)
    addq    $1, %rax
    cmpq    %rax, %r12
    jl      .Lx2_scalar_loop

.Lx2_outer_next:
    addq    $1, %rbx
    jmp     .Lx2_outer_loop

.Lx2_outer_done:

    # Clean up AVX state
    vzeroupper

    # Epilogue
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
