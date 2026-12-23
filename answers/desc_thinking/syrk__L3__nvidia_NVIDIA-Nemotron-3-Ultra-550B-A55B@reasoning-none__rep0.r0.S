.section .text
.global syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = m (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = C (double*)
    # rcx = A (const double*)

    # Move arguments to stable registers
    movq %rdi, %r8       # r8 = n
    movq %rsi, %r9       # r9 = m
    movq %rdx, %r10      # r10 = C
    movq %rcx, %r11      # r11 = A

    # Broadcast alpha and beta to YMM registers (4 doubles each)
    vbroadcastsd %xmm0, %ymm0    # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1    # ymm1 = [beta, beta, beta, beta]

    # Check if n <= 0
    testq %r8, %r8
    jle .L_exit

    # Outer loop over i (rows of C and A)
    xorq %rbx, %rbx            # %rbx = i = 0
.L_loop_i:
    cmpq %r8, %rbx
    jge .L_exit                # if i >= n, exit

    # Compute base pointer for row i of C: C + i * n * 8
    movq %rbx, %r12
    imulq %r8, %r12            # r12 = i * n
    leaq (%r10, %r12, 8), %r14 # r14 = &C[i][0]

    # Compute base pointer for row i of A: A + i * m * 8
    movq %rbx, %r13
    imulq %r9, %r13            # r13 = i * m
    leaq (%r11, %r13, 8), %r15 # r15 = &A[i][0]

    # Inner loop over j (columns of C, 0 <= j <= i)
    xorq %r12, %r12            # %r12 = j = 0
.L_loop_j:
    cmpq %rbx, %r12
    jg .L_next_i               # if j > i, go to next i

    # Compute base pointer for row j of A: A + j * m * 8
    movq %r12, %rax
    imulq %r9, %rax            # rax = j * m
    leaq (%r11, %rax, 8), %rax # rax = &A[j][0]

    # Compute dot product of row i and row j of A (length m)
    # Accumulator in ymm2 (vector) for 4 elements at a time
    vxorpd %ymm2, %ymm2, %ymm2 # ymm2 = 0

    xorq %r13, %r13            # %r13 = k = 0
.L_loop_k:
    cmpq %r9, %r13
    jge .L_end_k               # if k >= m, finish dot product

    # Remaining elements in k-loop
    movq %r9, %rdx
    subq %r13, %rdx            # rdx = m - k
    cmpq $4, %rdx
    jl .L_k_scalar             # if less than 4, handle scalar

    # Vectorized: load 4 doubles from A[i][k] and A[j][k]
    vmovupd (%r15, %r13, 8), %ymm3   # ymm3 = A[i][k:k+3]
    vmovupd (%rax, %r13, 8), %ymm4   # ymm4 = A[j][k:k+3]
    vmulpd %ymm4, %ymm3, %ymm3       # ymm3 = A[i] * A[j]
    vaddpd %ymm3, %ymm2, %ymm2       # accumulate
    addq $4, %r13
    jmp .L_loop_k

.L_k_scalar:
    # Scalar remainder for k (1, 2, or 3 elements)
    movsd (%r15, %r13, 8), %xmm3
    movsd (%rax, %r13, 8), %xmm4
    mulsd %xmm4, %xmm3
    # Add to lower 64 bits of ymm2 (which holds the sum)
    vaddsd %xmm3, %xmm2, %xmm2
    addq $1, %r13
    cmpq %r9, %r13
    jl .L_k_scalar
    jmp .L_end_k

.L_end_k:
    # Horizontal sum of ymm2 to get scalar dot product
    vextractf128 $1, %ymm2, %xmm3    # high 128 bits -> xmm3
    vaddpd %xmm3, %xmm2, %xmm2       # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2      # horizontal add pairs
    vhaddpd %xmm2, %xmm2, %xmm2      # now sum in xmm2[0]

    # Multiply by alpha
    vmulsd %xmm0, %xmm2, %xmm2       # xmm2 = alpha * dot

    # Load C[i][j], compute beta * C[i][j] + alpha * dot
    movsd (%r14, %r12, 8), %xmm3     # xmm3 = C[i][j]
    mulsd %xmm1, %xmm3               # xmm3 = beta * C[i][j]
    addsd %xmm2, %xmm3               # xmm3 += alpha * dot
    movsd %xmm3, (%r14, %r12, 8)     # store back to C[i][j]

    # Next j
    addq $1, %r12
    jmp .L_loop_j

.L_next_i:
    addq $1, %rbx
    jmp .L_loop_i

.L_exit:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk
