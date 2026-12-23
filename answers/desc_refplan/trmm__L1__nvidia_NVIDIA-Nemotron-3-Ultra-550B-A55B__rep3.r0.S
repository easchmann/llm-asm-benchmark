.section .text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Arguments (System V AMD64 ABI):
    # rdi = m (rows of A, rows of B)
    # rsi = n (columns of B)
    # rdx = A (m x m matrix, row-major)
    # rcx = B (m x n matrix, row-major, input/output)
    # xmm0 = alpha (scalar double)

    # Compute row strides in bytes
    movq %rsi, %r13           # r13 = n
    shlq $3, %r13             # r13 = stride_B = n * 8
    movq %rdi, %r14           # r14 = m
    shlq $3, %r14             # r14 = stride_A = m * 8

    # Broadcast alpha to full YMM register for vector scaling
    vbroadcastsd %xmm0, %ymm0

    # Vector loop limit (largest multiple of 4 <= n)
    movq %rsi, %r12
    andq $-4, %r12            # r12 = n_vec

    # Initialize pointer to current row of B (i = 0)
    movq %rcx, %r8            # r8 = ptr_B_i = B

    # Initialize row index i = 0
    xorq %r9, %r9             # r9 = i

.L_outer_i:
    # Loop over rows i = 0 .. m-1
    cmpq %rdi, %r9
    jge .L_end_outer

    # Initialize k = i + 1
    leaq 1(%r9), %r11         # r11 = k

    # ptr_B_k = ptr_B_i + stride_B (points to row i+1)
    leaq (%r8, %r13), %r10    # r10 = ptr_B_k

    # ptr_A = &A[k][i] for k = i+1
    # A[k][i] offset = (k * m + i) * 8 = k * stride_A + i * 8
    movq %r9, %rax
    imulq %r14, %rax          # rax = i * stride_A
    addq %r14, %rax           # rax = (i+1) * stride_A
    leaq (%rdx, %rax), %rax   # rax = A + (i+1)*stride_A
    leaq (%rax, %r9, 8), %rax # rax += i*8 = &A[i+1][i]

.L_inner_k:
    # Loop over k = i+1 .. m-1
    cmpq %rdi, %r11
    jge .L_end_inner_k

    # Broadcast A[k][i] to all lanes of ymm2
    vbroadcastsd (%rax), %ymm2

    # Vectorized inner product over j (step 4)
    xorq %rbx, %rbx           # rbx = j

.L_vec_j:
    cmpq %r12, %rbx
    jge .L_scalar_j

    vmovupd (%r10, %rbx, 8), %ymm3   # Load B[k][j..j+3]
    vmovupd (%r8, %rbx, 8), %ymm4    # Load B[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3       # ymm3 = A[k][i] * B[k][j]
    vaddpd %ymm3, %ymm4, %ymm4       # ymm4 = B[i][j] + ...
    vmovupd %ymm4, (%r8, %rbx, 8)    # Store B[i][j]

    addq $4, %rbx
    jmp .L_vec_j

.L_scalar_j:
    # Scalar tail for j = n_vec .. n-1
    cmpq %rsi, %rbx
    jge .L_end_j_loop

    movsd (%r10, %rbx, 8), %xmm3     # Load B[k][j]
    movsd (%r8, %rbx, 8), %xmm4      # Load B[i][j]
    mulsd %xmm2, %xmm3               # xmm3 = A[k][i] * B[k][j]
    addsd %xmm3, %xmm4               # xmm4 = B[i][j] + ...
    movsd %xmm4, (%r8, %rbx, 8)      # Store B[i][j]

    incq %rbx
    jmp .L_scalar_j

.L_end_j_loop:
    # Advance to next k
    addq %r14, %rax           # ptr_A += stride_A
    addq %r13, %r10           # ptr_B_k += stride_B
    incq %r11                 # k++
    jmp .L_inner_k

.L_end_inner_k:
    # Scale row i by alpha
    xorq %rbx, %rbx           # rbx = j

.L_scale_vec:
    cmpq %r12, %rbx
    jge .L_scale_scalar

    vmovupd (%r8, %rbx, 8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)

    addq $4, %rbx
    jmp .L_scale_vec

.L_scale_scalar:
    cmpq %rsi, %rbx
    jge .L_end_scale

    movsd (%r8, %rbx, 8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8, %rbx, 8)

    incq %rbx
    jmp .L_scale_scalar

.L_end_scale:
    # Advance to next row i
    addq %r13, %r8            # ptr_B_i += stride_B
    incq %r9                  # i++
    jmp .L_outer_i

.L_end_outer:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size trmm, .-trmm
