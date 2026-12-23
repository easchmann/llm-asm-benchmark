# GNU assembler, AT&T syntax, x86-64 Linux
# void heat3d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save caller-saved registers we will use
    # Arguments:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B

    movq %rdi, %r14        # r14 = tsteps
    movq %rsi, %r15        # r15 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = B

    # Precompute n*n in a register for index calculations
    # n2 = n * n
    movq %r15, %rax
    imulq %r15, %rax       # rax = n*n
    movq %rax, %rbp        # rbp = n*n (callee-saved, we saved rbp)

    # Precompute the constant 0.125 as a double
    # 0.125 = 1/8 = 0x3FC0000000000000
    movq $0x3fc0000000000000, %xmm0
    # Actually, let's use movsd from a memory operand or just use the constant
    # Better: use movapd with a pair, or just use the immediate form
    # Let me use a different approach - store 0.125 in a scalar
    # Actually in AT&T gas, we can use:
    # movsd $0.125, %xmm0 - but this requires the immediate to be encoded
    # Let's use a constant in memory or use movq with the bits
    # 0.125 in double: 0x3FC0000000000000
    movq $0x3fc0000000000000, %r8
    movq %r8, %xmm0
    # Actually, let me just use the standard approach
    # I'll define a constant

    # Let me restructure. The formula simplifies to:
    # new = 0.125*(A[i+1,j,k] + A[i-1,j,k] + A[i,j+1,k] + A[i,j-1,k] + A[i,j,k+1] + A[i,j,k-1])
    #       + (1 - 6*0.125) * A[i,j,k]
    # = 0.125 * (sum of 6 neighbors) + 0.25 * A[i,j,k]
    #
    # Wait: 0.125 * (-2*x) appears 3 times, so -2*0.125*3 = -0.75
    # And +x appears 3 times from the 0.125 terms (once each) plus the final +x
    # So coefficient of center = 3*0.125*(-2) + 3*0.125 + 1 = -0.75 + 0.375 + 1 = 0.625
    # Wait let me recompute:
    # Each direction: 0.125*(A[+1] - 2*A[center] + A[-1])
    # Three such terms: 0.125*(sum of 6 neighbors - 6*A[center])
    # Plus A[center]
    # = 0.125 * sum_of_6_neighbors - 0.75*A[center] + A[center]
    # = 0.125 * sum_of_6_neighbors + 0.25 * A[center]
    #
    # So: result = 0.125 * (A[i+1,j,k] + A[i-1,j,k] + A[i,j+1,k] + A[i,j-1,k] + A[i,j,k+1] + A[i,j,k-1]) + 0.25 * A[i,j,k]

    # Let me use scalar SSE for clarity and correctness
    # I'll load constants:
    # C1 = 0.125, C2 = 0.25

    # Time loop: for t = 0; t < tsteps; t++
    # Inner loops: i,j,k from 1 to n-2

    # Since n is variable, I'll use nested loops with general index computation.

    # This will be slow but correct. Let me write it step by step.

    # I'll use:
    # %r14 = tsteps
    # %r15 = n
    # %r12 = A base
    # %r13 = B base
    # %rbp = n*n

    # For each time step, do two passes.

    # Let's use a loop for tsteps
    movq $0, %rax          # t = 0

t_loop:
    cmpq %r14, %rax
    jge t_loop_end

    # Pass 1: A -> B
    # for i=1; i<n-1; i++
    #   for j=1; j<n-1; j++
    #     for k=1; k<n-1; k++
    #       B[i,j,k] = 0.125*(A[i+1,j,k]+A[i-1,j,k]+A[i,j+1,k]+A[i,j-1,k]+A[i,j,k+1]+A[i,j,k-1]) + 0.25*A[i,j,k]

    movq $1, %rcx          # i = 1
    subq $1, %r15          # r15 = n-1 (temp, will restore)
    # Actually, let me keep n in r15 and compute n-1 separately
    movq %r15, %rdx
    subq $1, %rdx          # rdx = n-1

i_loop1:
    cmpq %rdx, %rcx        # if i >= n-1, break
    jge i_loop1_end

    # For this i, compute i*n*n offset
    imulq %rbp, %rcx       # rcx = i * n*n
    movq %rcx, %rsi        # save base offset for this i

    movq $1, %rdx          # j = 1

j_loop1:
    cmpq %rsi, %rdx        # wait, I need to compare j with n-1
    # I overwrote rdx. Let me use different registers.

    # Let me restart with cleaner register usage.

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Let me rewrite this properly. I'll be more careful.

    .previous

# Let me restart the whole function cleanly.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B

    movq %rdi, %r14        # r14 = tsteps
    movq %rsi, %r15        # r15 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = B

    # n2 = n * n
    movq %r15, %rax
    imulq %r15, %rax
    movq %rax, %rbp        # rbp = n*n

    # n_minus_1 = n - 1
    movq %r15, %rbx
    subq $1, %rbx          # rbx = n-1

    # Load constants 0.125 and 0.25
    # 0.125 = 0x3FC0000000000000
    # 0.25  = 0x3FE0000000000000
    # I'll load them into xmm registers as needed

    # Time loop
    movq $0, %rax          # t = 0

t_loop:
    cmpq %r14, %rax
    jge t_loop_end

    # ========== Pass 1: Compute B from A ==========
    movq $1, %rcx          # i = 1

i_loop1:
    cmpq %rbx, %rcx        # if i >= n-1, done
    jge i_loop1_end

    # offset_i = i * n*n
    movq %rcx, %rax
    imulq %rbp, %rax       # rax = i * n*n

    movq $1, %rdx          # j = 1

j_loop1:
    cmpq %rbx, %rdx        # if j >= n-1, done
    jge j_loop1_end

    # offset_ij = (i*n + j) * n = i*n*n + j*n
    # rax already has i*n*n
    movq %rdx, %rsi
    imulq %r15, %rsi       # rsi = j * n
    addq %rax, %rsi        # rsi = i*n*n + j*n = base offset for (i,j,*)

    movq $1, %r8           # k = 1

k_loop1:
    cmpq %rbx, %r8         # if k >= n-1, done
    jge k_loop1_end

    # center index = i*n*n + j*n + k = rsi + r8
    movq %r8, %rax
    addq %rsi, %rax        # rax = center index in A

    # Load A[i,j,k]
    leaq (%r12, %rax, 8), %rdi
    movsd (%rdi), %xmm0    # xmm0 = A[i,j,k]

    # Load neighbors and accumulate sum
    # A[i+1,j,k]: index = (i+1)*n*n + j*n + k = i*n*n + n*n + j*n + k
    #            = center_index + n*n
    movq %rax, %rsi
    addq %rbp, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm1    # xmm1 = A[i+1,j,k]

    # A[i-1,j,k]: index = center_index - n*n
    movq %rax, %rsi
    subq %rbp, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm2    # xmm2 = A[i-1,j,k]

    # A[i,j+1,k]: index = center_index + n
    movq %rax, %rsi
    addq %r15, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm3    # xmm3 = A[i,j+1,k]

    # A[i,j-1,k]: index = center_index - n
    movq %rax, %rsi
    subq %r15, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm4    # xmm4 = A[i,j-1,k]

    # A[i,j,k+1]: index = center_index + 1
    movq %rax, %rsi
    addq $1, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm5    # xmm5 = A[i,j,k+1]

    # A[i,j,k-1]: index = center_index - 1
    movq %rax, %rsi
    subq $1, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm6    # xmm6 = A[i,j,k-1]

    # Sum all 6 neighbors
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4     # xmm4 = sum of 6 neighbors
    movsd %xmm4, %xmm7     # xmm7 = sum

    # result = 0.125 * sum + 0.25 * center
    # Load 0.125
    movq $0x3fc0000000000000, %r8
    movq %r8, %xmm1
    mulsd %xmm7, %xmm1     # xmm1 = 0.125 * sum

    # Load 0.25
    movq $0x3fe0000000000000, %r8
    movq %r8, %xmm2
    mulsd %xmm0, %xmm2     # xmm2 = 0.25 * A[i,j,k]

    addsd %xmm1, %xmm2     # xmm2 = result

    # Store to B[i,j,k]
    # rax still has center index (wait, let me check - I used rax earlier and may have overwritten it)
    # Let me reload: I'll recompute or save it. Actually, let me save the center index properly.

    # Hmm, I lost track. Let me redo this more carefully.

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# OK let me just write the clean version from scratch with proper register management.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14        # r14 = tsteps
    movq %rsi, %r15        # r15 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = B

    # rbp = n*n
    movq %r15, %rax
    imulq %r15, %rax
    movq %rax, %rbp

    # rbx = n-1
    movq %r15, %rbx
    subq $1, %rbx

    # Constants
    # I'll use movq with the double bits each time

    movq $0, %rax          # t = 0

.t_loop:
    cmpq %r14, %rax
    jge .t_end

    # ===== Pass 1: B = f(A) =====
    movq $1, %rcx          # i

.i1:
    cmpq %rbx, %rcx
    jge .i1_end

    # base_i = i * n*n
    movq %rcx, %rax
    imulq %rbp, %rax       # rax = i*n*n

    movq $1, %rdx          # j

.j1:
    cmpq %rbx, %rdx
    jge .j1_end

    # base_ij = i*n*n + j*n
    movq %rdx, %rsi
    imulq %r15, %rsi
    addq %rax, %rsi        # rsi = base_ij

    movq $1, %r8           # k

.k1:
    cmpq %rbx, %r8
    jge .k1_end

    # center = base_ij + k
    movq %r8, %rax
    addq %rsi, %rax        # rax = center index

    # Load center
    leaq (%r12, %rax, 8), %rdi
    movsd (%rdi), %xmm0

    # A[i+1,j,k] = center + n*n
    movq %rax, %rsi
    addq %rbp, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm1

    # A[i-1,j,k] = center - n*n
    movq %rax, %rsi
    subq %rbp, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm2

    # A[i,j+1,k] = center + n
    movq %rax, %rsi
    addq %r15, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm3

    # A[i,j-1,k] = center - n
    movq %rax, %rsi
    subq %r15, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm4

    # A[i,j,k+1] = center + 1
    movq %rax, %rsi
    addq $1, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm5

    # A[i,j,k-1] = center - 1
    movq %rax, %rsi
    subq $1, %rsi
    leaq (%r12, %rsi, 8), %rdi
    movsd (%rdi), %xmm6

    # Sum neighbors
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4     # xmm4 = sum6
    movsd %xmm4, %xmm7

    # 0.125 * sum6
    movq $0x3fc0000000000000, %r8
    movq %r8, %xmm1
    mulsd %xmm7, %xmm1

    # 0.25 * center
    movq $0x3fe0000000000000, %r8
    movq %r8, %xmm2
    mulsd %xmm0, %xmm2

    addsd %xmm1, %xmm2     # xmm2 = result

    # Store to B[center]
    leaq (%r13, %rax, 8), %rdi
    movsd %xmm2, (%rdi)

    # k++
    addq $1, %r8
    jmp .k1

.k1_end:
    # j++
    addq $1, %rdx
    jmp .j1

.j1_end:
    # i++
    addq $1, %rcx
    jmp .i1

.i1_end:
    # ===== Pass 2: A = f(B) =====
    movq $1, %rcx          # i

.i2:
    cmpq %rbx, %rcx
    jge .i2_end

    movq %rcx, %rax
    imulq %rbp, %rax       # rax = i*n*n

    movq $1, %rdx          # j

.j2:
    cmpq %rbx, %rdx
    jge .j2_end

    movq %rdx, %rsi
    imulq %r15, %rsi
    addq %rax, %rsi        # rsi = base_ij

    movq $1, %r8           # k

.k2:
    cmpq %rbx, %r8
    jge .k2_end

    movq %r8, %rax
    addq %rsi, %rax        # rax = center index

    leaq (%r13, %rax, 8), %rdi
    movsd (%rdi), %xmm0

    movq %rax, %rsi
    addq %rbp, %rsi
    leaq (%r13, %rsi, 8), %rdi
    movsd (%rdi), %xmm1

    movq %rax, %rsi
    subq %rbp, %rsi
    leaq (%r13, %rsi, 8), %rdi
    movsd (%rdi), %xmm2

    movq %rax, %rsi
    addq %r15, %rsi
    leaq (%r13, %rsi, 8), %rdi
    movsd (%rdi), %xmm3

    movq %rax, %rsi
    subq %r15, %rsi
    leaq (%r13, %rsi, 8), %rdi
    movsd (%rdi), %xmm4

    movq %rax, %rsi
    addq $1, %rsi
    leaq (%r13, %rsi, 8), %rdi
    movsd (%rdi), %xmm5

    movq %rax, %rsi
    subq $1, %rsi
    leaq (%r13, %rsi, 8), %rdi
    movsd (%rdi), %xmm6

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    movsd %xmm4, %xmm7

    movq $0x3fc0000000000000, %r8
    movq %r8, %xmm1
    mulsd %xmm7, %xmm1

    movq $0x3fe0000000000000, %r8
    movq %r8, %xmm2
    mulsd %xmm0, %xmm2

    addsd %xmm1, %xmm2

    leaq (%r12, %rax, 8), %rdi
    movsd %xmm2, (%rdi)

    addq $1, %r8
    jmp .k2

.k2_end:
    addq $1, %rdx
    jmp .j2

.j2_end:
    addq $1, %rcx
    jmp .i2

.i2_end:
    # t++
    addq $1, %rax
    jmp .t_loop

.t_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d
