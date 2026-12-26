.section .text
.global mvt
.type mvt, @function
mvt:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    movq %rdi, %rbx       # rbx = n
    movq %rsi, %r12       # r12 = x1
    movq %rdx, %r13       # r13 = x2
    movq %rcx, %r14       # r14 = y_1
    movq %r8, %r15        # r15 = y_2
    movq %r9, %rbp        # rbp = A (base address)

    testq %rbx, %rbx
    jle .L_return

    # =========================================================
    # Part 1: x1[i] += sum_{j=0}^{n-1} A[i*n + j] * y_1[j]
    # Row-major access: contiguous, vectorizable with AVX2 (4 doubles/iter)
    # =========================================================
    xorq %rax, %rax               # i = 0
.L_outer_i1:
    vxorpd %ymm0, %ymm0, %ymm0    # vector accumulator = 0
    leaq (%rbp, %rax, 8), %rdi    # rdi = &A[i*n]
    movq %r14, %rsi               # rsi = y_1
    xorq %rcx, %rcx               # j = 0

    # Vectorized loop (4 doubles per iteration)
    movq %rbx, %rdx
    shrq $2, %rdx                 # rdx = n / 4
    testq %rdx, %rdx
    jz .L_scalar_tail1

.L_vec_loop1:
    vmovupd (%rdi, %rcx, 8), %ymm1        # load A[i*n + j .. j+3]
    vmovupd (%rsi, %rcx, 8), %ymm2        # load y_1[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm1            # multiply
    vaddpd %ymm1, %ymm0, %ymm0            # accumulate
    addq $4, %rcx
    decq %rdx
    jnz .L_vec_loop1

    # Horizontal sum of ymm0 -> xmm0 (sum in low 64 bits)
    vextractf128 $1, %ymm0, %xmm1         # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0            # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0           # horizontal add
    vhaddpd %xmm0, %xmm0, %xmm0           # horizontal add -> sum in xmm0[63:0]

.L_scalar_tail1:
    # Remainder loop (n % 4 elements)
    movq %rbx, %rdx
    andq $3, %rdx                 # rdx = n % 4
    testq %rdx, %rdx
    jz .L_update_x1

.L_scalar_loop1:
    vmovsd (%rdi, %rcx, 8), %xmm1         # A[i*n + j]
    vmulsd (%rsi, %rcx, 8), %xmm1, %xmm1  # * y_1[j]
    vaddsd %xmm1, %xmm0, %xmm0            # scalar accumulate
    incq %rcx
    decq %rdx
    jnz .L_scalar_loop1

.L_update_x1:
    # x1[i] += accumulated sum
    vmovsd (%r12, %rax, 8), %xmm1         # load x1[i]
    vaddsd %xmm0, %xmm1, %xmm1            # add sum
    vmovsd %xmm1, (%r12, %rax, 8)         # store back

    incq %rax
    cmpq %rbx, %rax
    jl .L_outer_i1

    # =========================================================
    # Part 2: x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y_2[j]
    # Column access: strided. Vectorize by accumulating into 4
    # independent partial sums, then combining them.
    # =========================================================
    xorq %rax, %rax               # i = 0
.L_outer_i2:
    vxorpd %ymm0, %ymm0, %ymm0    # vector accumulator = 0
    movq %r15, %rsi               # rsi = y_2
    xorq %rcx, %rcx               # j = 0

    # Vectorized loop: process 4 consecutive j values per iteration.
    # For each k in 0..3, we load A[(j+k)*n + i] and y_2[j+k].
    # A addresses are strided by n*8 bytes. We load each with vmovsd
    # and merge into a vector with vinsertf128.
    movq %rbx, %rdx
    shrq $2, %rdx                 # rdx = n / 4
    testq %rdx, %rdx
    jz .L_scalar_tail2

    leaq 0(%rbp, %rax, 8), %r8    # r8 = &A[i] (column base)
    leaq (%rbx, %rbx, 2), %r9     # r9 = 4*n (stride for next 4-row block)
    shlq $3, %r9                  # r9 = 4*n*8 bytes

.L_vec_loop2:
    # Load 4 elements of y_2 contiguously
    vmovupd (%rsi, %rcx, 8), %ymm1

    # Load A[j*n + i] for j = rcx, rcx+1, rcx+2, rcx+3 into ymm2
    vmovsd (%r8, %rcx, 8), %xmm2          # k=0
    vmovsd (%r8, %rcx, 8), %xmm3          # k=1 (temp)
    vmovsd 8(%r8, %rcx, 8), %xmm3         # k=1
    vinsertf128 $1, %xmm3, %ymm2, %ymm2   # merge k=1 into high lane
    vmovsd 16(%r8, %rcx, 8), %xmm3        # k=2
    vinsertf128 $0, %xmm3, %ymm2, %ymm2   # merge k=2 into low lane (bits 128-191)
    vmovsd 24(%r8, %rcx, 8), %xmm3        # k=3
    vinsertf128 $1, %xmm3, %ymm2, %ymm2   # merge k=3 into high lane (bits 192-255)

    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %rcx
    decq %rdx
    jnz .L_vec_loop2

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L_scalar_tail2:
    # Remainder loop (n % 4 elements)
    movq %rbx, %rdx
    andq $3, %rdx
    testq %rdx, %rdx
    jz .L_update_x2

    leaq 0(%rbp, %rax, 8), %r8    # r8 = &A[i]
.L_scalar_loop2:
    vmovsd (%r8, %rcx, 8), %xmm1          # A[j*n + i]
    vmulsd (%rsi, %rcx, 8), %xmm1, %xmm1  # * y_2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    decq %rdx
    jnz .L_scalar_loop2

.L_update_x2:
    # x2[i] += accumulated sum
    vmovsd (%r13, %rax, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13, %rax, 8)

    incq %rax
    cmpq %rbx, %rax
    jl .L_outer_i2

.L_return:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
