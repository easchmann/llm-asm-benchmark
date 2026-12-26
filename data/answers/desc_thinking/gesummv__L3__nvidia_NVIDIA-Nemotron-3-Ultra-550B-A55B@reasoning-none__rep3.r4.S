/*
 * gesummv implementation using AVX2 instructions.
 * Computes y = alpha * A * x + beta * B * x
 *
 * Arguments (System V AMD64 ABI):
 *   RDI: n (long)
 *   XMM0: alpha (double)
 *   XMM1: beta (double)
 *   RSI: A (const double*)
 *   RDX: B (const double*)
 *   RCX: tmp (double*)
 *   R8:  x (const double*)
 *   R9:  y (double*)
 */
.text
.globl gesummv
.type gesummv, @function
gesummv:
    # --- Prologue & Argument Save ---
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments into callee-saved registers
    movq %rdi, %rbp     # rbp = n
    movq %rsi, %r12     # r12 = A
    movq %rdx, %r13     # r13 = B
    movq %rcx, %r14     # r14 = tmp
    movq %r8, %r15      # r15 = x
    # r9 = y (keep in r9)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = [beta, beta, beta, beta]

    # --- Phase 1: tmp = alpha * A * x ---
    xorl %eax, %eax             # eax = i (row index)

.outer_loop_A:
    cmpq %rbp, %rax
    jge .done_A

    # Save row index i (in rax) to rbx before it gets overwritten by imul
    movq %rax, %rbx             # rbx = i

    # Initialize accumulator for dot product
    vxorpd %ymm2, %ymm2, %ymm2  # ymm2 = sum vector (4 doubles)

    # Pointers for current row
    # A is row-major: A[i*n + j]
    imulq %rbp, %rax            # rax = i * n
    leaq (%r12,%rax,8), %rdi    # rdi = &A[i*n]
    movq %r15, %rsi             # rsi = x

    # Inner loop over columns j, step 4
    xorl %ecx, %ecx             # ecx = j
.inner_loop_A:
    cmpq %rbp, %rcx
    jge .horizontal_add_A

    # Load 4 elements from A row
    vmovupd (%rdi,%rcx,8), %ymm3   # ymm3 = A[i, j:j+3]
    # Load 4 elements from x
    vmovupd (%rsi,%rcx,8), %ymm4   # ymm4 = x[j:j+3]

    # Multiply A * x
    vmulpd %ymm4, %ymm3, %ymm3     # ymm3 = A*x

    # Accumulate
    vaddpd %ymm3, %ymm2, %ymm2     # ymm2 += ymm3

    addq $4, %rcx
    jmp .inner_loop_A

.horizontal_add_A:
    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 128 bits
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] += xmm2[1]
    # xmm2[0] now contains the dot product

    # Multiply by alpha
    vmulsd %xmm0, %xmm2, %xmm2

    # Store to tmp[i] using saved row index rbx
    movsd %xmm2, (%r14,%rbx,8)      # tmp[i] = alpha * dot(A[i,:], x)

    # Next row: i++ -> i = i + 1
    movq %rbx, %rax
    addq $1, %rax
    jmp .outer_loop_A

.done_A:
    # --- Phase 2: y = tmp + beta * B * x ---
    xorl %eax, %eax             # eax = i (row index)

.outer_loop_B:
    cmpq %rbp, %rax
    jge .done_B

    # Save row index i (in rax) to rbx before it gets overwritten by imul
    movq %rax, %rbx             # rbx = i

    # Load tmp[i] into accumulator (broadcast to all 4 lanes of ymm2)
    vbroadcastsd (%r14,%rbx,8), %ymm2   # ymm2 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    # Pointers for current row of B
    imulq %rbp, %rax            # rax = i * n
    leaq (%r13,%rax,8), %rdi    # rdi = &B[i*n]
    movq %r15, %rsi             # rsi = x

    # Inner loop over columns j, step 4
    xorl %ecx, %ecx             # ecx = j
.inner_loop_B:
    cmpq %rbp, %rcx
    jge .handle_remainder_B

    # Load 4 elements from B row
    vmovupd (%rdi,%rcx,8), %ymm3   # ymm3 = B[i, j:j+3]
    # Load 4 elements from x
    vmovupd (%rsi,%rcx,8), %ymm4   # ymm4 = x[j:j+3]

    # Multiply B * x
    vmulpd %ymm4, %ymm3, %ymm3     # ymm3 = B*x

    # Scale by beta
    vmulpd %ymm1, %ymm3, %ymm3     # ymm3 = beta * B * x

    # Accumulate
    vaddpd %ymm3, %ymm2, %ymm2     # ymm2 += ymm3

    addq $4, %rcx
    jmp .inner_loop_B

.handle_remainder_B:
    # Handle remainder elements (n % 4 != 0)
    cmpq %rbp, %rcx
    jge .horizontal_add_B

.remainder_loop_B:
    # Load single element from B and x
    vmovsd (%rdi,%rcx,8), %xmm3     # xmm3 = B[i, j]
    vmovsd (%rsi,%rcx,8), %xmm4     # xmm4 = x[j]

    # Multiply and scale by beta
    vmulsd %xmm4, %xmm3, %xmm3      # xmm3 = B*x
    vmulsd %xmm1, %xmm3, %xmm3      # xmm3 = beta * B * x

    # Accumulate into low lane of ymm2
    vaddsd %xmm3, %xmm2, %xmm2      # ymm2[0] += xmm3

    addq $1, %rcx
    cmpq %rbp, %rcx
    jl .remainder_loop_B

.horizontal_add_B:
    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 128 bits
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] += xmm2[1]
    # xmm2[0] now contains tmp[i] + beta * dot(B[i,:], x)

    # Store to y[i] using saved row index rbx
    movsd %xmm2, (%r9,%rbx,8)       # y[i] = result

    # Next row: i++ -> i = i + 1
    movq %rbx, %rax
    addq $1, %rax
    jmp .outer_loop_B

.done_B:
    # --- Epilogue ---
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
