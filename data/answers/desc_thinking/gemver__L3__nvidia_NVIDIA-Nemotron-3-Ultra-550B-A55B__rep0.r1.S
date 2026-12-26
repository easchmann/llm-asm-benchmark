.section .text
.globl gemver
.type gemver, @function
.align 16

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %rbx          # n
    movq    %rbx, %rbp
    shlq    $3, %rbp            # stride = n*8

    # After 6 pushes, stack offsets for w, x, y, z:
    # 56(%rsp) = w, 64(%rsp) = x, 72(%rsp) = y, 80(%rsp) = z
    movq    56(%rsp), %r12      # w
    movq    64(%rsp), %r13      # x
    movq    72(%rsp), %r14      # y
    movq    80(%rsp), %r15      # z

    # Remaining args in registers:
    # %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    # %xmm0 = alpha, %xmm1 = beta
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta  (broadcast)

    # Vector limit = n & ~3
    movq    %rbx, %rdi
    andq    $-4, %rdi           # %rdi = vec_limit

    ########################################
    # Phase 1: A += u1*v1^T + u2*v2^T
    ########################################
    xorq    %r10, %r10          # i = 0
    movq    %rsi, %rax          # row_ptr = A

.p1_outer:
    cmpq    %r10, %rbx
    jge     .p1_outer_end

    # Load u1[i] and u2[i], broadcast to YMM
    vmovsd  (%rdx, %r10, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = u1_i
    vmovsd  (%r8, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = u2_i

    xorq    %r11, %r11          # j = 0

.p1_inner_vec:
    cmpq    %r11, %rdi
    jge     .p1_inner_scalar

    # Vectorized: process 4 doubles
    vmovupd (%rcx, %r11, 8), %ymm4   # v1[j:j+4]
    vmovupd (%r9, %r11, 8), %ymm5    # v2[j:j+4]
    vmovupd (%rax, %r11, 8), %ymm6   # A[i*n + j]

    # A += u1_i * v1 + u2_i * v2
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmovupd %ymm6, (%rax, %r11, 8)

    addq    $4, %r11
    jmp     .p1_inner_vec

.p1_inner_scalar:
    cmpq    %r11, %rbx
    jge     .p1_inner_end

    vmovsd  (%rcx, %r11, 8), %xmm4
    vmovsd  (%r9, %r11, 8), %xmm5
    vmovsd  (%rax, %r11, 8), %xmm6
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax, %r11, 8)

    incq    %r11
    jmp     .p1_inner_scalar

.p1_inner_end:
    incq    %r10
    addq    %rbp, %rax          # row_ptr += stride
    jmp     .p1_outer

.p1_outer_end:

    ########################################
    # Phase 2: x += beta * (A^T * y) + z
    ########################################
    xorq    %r10, %r10          # j = 0
    movq    %rsi, %rax          # row_ptr = A (row j)

.p2_outer:
    cmpq    %r10, %rbx
    jge     .p2_outer_end

    # Load y[j], broadcast, multiply by beta
    vmovsd  (%r14, %r10, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = y_j
    vmulpd  %ymm1, %ymm2, %ymm2 # ymm2 = beta * y_j

    xorq    %r11, %r11          # i = 0

.p2_inner_vec:
    cmpq    %r11, %rdi
    jge     .p2_inner_scalar

    vmovupd (%rax, %r11, 8), %ymm4   # A[j*n + i]
    vmovupd (%r13, %r11, 8), %ymm5   # x[i:i+4]

    # x += beta*y_j * A_row
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13, %r11, 8)

    addq    $4, %r11
    jmp     .p2_inner_vec

.p2_inner_scalar:
    cmpq    %r11, %rbx
    jge     .p2_inner_end

    vmovsd  (%rax, %r11, 8), %xmm4
    vmovsd  (%r13, %r11, 8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13, %r11, 8)

    incq    %r11
    jmp     .p2_inner_scalar

.p2_inner_end:
    incq    %r10
    addq    %rbp, %rax          # row_ptr += stride
    jmp     .p2_outer

.p2_outer_end:

    # Add z to x
    xorq    %r11, %r11          # i = 0

.p2_addz_vec:
    cmpq    %r11, %rdi
    jge     .p2_addz_scalar

    vmovupd (%r13, %r11, 8), %ymm4
    vmovupd (%r15, %r11, 8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %r11, 8)

    addq    $4, %r11
    jmp     .p2_addz_vec

.p2_addz_scalar:
    cmpq    %r11, %rbx
    jge     .p2_addz_end

    vmovsd  (%r13, %r11, 8), %xmm4
    vmovsd  (%r15, %r11, 8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13, %r11, 8)

    incq    %r11
    jmp     .p2_addz_scalar

.p2_addz_end:

    ########################################
    # Phase 3: w += alpha * (A * x)
    ########################################
    xorq    %r10, %r10          # i = 0
    movq    %rsi, %rax          # row_ptr = A

.p3_outer:
    cmpq    %r10, %rbx
    jge     .p3_outer_end

    vxorpd  %ymm2, %ymm2, %ymm2 # vector accumulator = 0

    xorq    %r11, %r11          # j = 0

.p3_inner_vec:
    cmpq    %r11, %rdi
    jge     .p3_vec_end

    vmovupd (%rax, %r11, 8), %ymm3   # A[i*n + j]
    vmovupd (%r13, %r11, 8), %ymm4   # x[j:j+4]

    # acc += A_row * x
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %r11
    jmp     .p3_inner_vec

.p3_vec_end:
    # Horizontal sum of ymm2 into xmm2 (scalar accumulator)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # sum in low 64 bits of xmm2

    # Scalar remainder loop
.p3_inner_scalar:
    cmpq    %r11, %rbx
    jge     .p3_inner_end

    vmovsd  (%rax, %r11, 8), %xmm3
    vmovsd  (%r13, %r11, 8), %xmm4
    vfmadd231sd %xmm3, %xmm4, %xmm2  # acc += A_ij * x_j

    incq    %r11
    jmp     .p3_inner_scalar

.p3_inner_end:
    # Multiply by alpha
    vmulsd  %xmm0, %xmm2, %xmm2

    # Add to w[i]
    vmovsd  (%r12, %r10, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12, %r10, 8)

    incq    %r10
    addq    %rbp, %rax          # row_ptr += stride
    jmp     .p3_outer

.p3_outer_end:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
