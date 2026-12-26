.globl jacobi1d
.section .rodata
.align 32
.LC0:
    .double 0x3fd5555555555555   # 1.0 / 3.0 (approx)
.text
jacebi1d:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Check if n <= 2 (need at least 3 interior points)
    movq %rsi, %r13
    subq $2, %r13               # r13 = n-2 (interior count)
    jle .Lreturn                # if n-2 <= 0, skip

    # r12 = tsteps (loop counter)
    movq %rdi, %r12

    # Load 1/3 constant into xmm8 (used for scalar tail) and ymm8 for vector
    vmovsd .LC0(%rip), %xmm8
    vbroadcastsd %xmm8, %ymm8

.Louter_loop:
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # i from 1 to n-2 inclusive (r13 is count = n-2)
    movq $1, %r14               # i = 1
    # Vector loop: process 4 elements at a time while possible
    movq %r13, %r15             # r15 = interior count
    subl $4, %r15d              # check if at least 4 remain
    jl .Lscalar_B               # if less than 4, jump to scalar
    # Align? No alignment assumptions.
.Lvector_B:
    # Load A[i-1], A[i], A[i+1], A[i+2] -> left
    leaq -8(%rdx), %rax         # A + (i-1)*8
    leaq (%rax,%r14,8), %rax    # A + (i-1)*8 + i*8 = A + (2*i-1)*8? No, better compute directly.
    # Actually compute addresses directly:
    # left = A + (i-1)*8
    movq %rdx, %rax
    leaq -8(%rax,%r14,8), %rax  # A + (i-1)*8
    vmovupd (%rax), %ymm0       # ymm0 = A[i-1..i+2]
    # center = A + i*8
    movq %rdx, %rax
    leaq (%rax,%r14,8), %rax    # A + i*8
    vmovupd (%rax), %ymm1       # ymm1 = A[i..i+3]
    # right = A + (i+1)*8
    movq %rdx, %rax
    leaq 8(%rax,%r14,8), %rax   # A + (i+1)*8
    vmovupd (%rax), %ymm2       # ymm2 = A[i+1..i+4]

    # sum = left + center + right
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    # multiply by 1/3
    vmulpd %ymm8, %ymm0, %ymm0

    # store to B[i..i+3]
    movq %rcx, %rax
    leaq (%rax,%r14,8), %rax    # B + i*8
    vmovupd %ymm0, (%rax)

    # increment i by 4
    addq $4, %r14
    # check if i+4 <= n-1 (i.e., i <= n-3) => i < n-2? For vector we need i+3 <= n-2 -> i <= n-3
    movq %r13, %r15
    subq $4, %r15               # r15 = n-6
    cmpq %r15, %r14
    jle .Lvector_B              # if i <= n-6, continue (since we process 4, we need i <= n-5? Actually condition: i+3 <= n-2 -> i <= n-5. Let's fix:
    # Better: we need i+3 <= n-2 -> i <= n-5
    # After adding 4, if i > n-5 we stop.
    # So update: we loop while i <= n-5
    # r15 = n-5
    movq %r13, %r15
    subq $3, %r15               # n-5
    cmpq %r15, %r14
    jle .Lvector_B              # if i <= n-5, continue

.Lscalar_B:
    # Scalar tail: from i (r14) to n-2
    cmpq %r13, %r14             # compare i with interior count (n-2)
    jg .Lend_first_loop
.Lscalar_B_loop:
    # compute B[i] scalar
    # load A[i-1], A[i], A[i+1]
    movq %rdx, %rax
    leaq -8(%rax,%r14,8), %rax  # A + (i-1)*8
    movsd (%rax), %xmm0         # A[i-1]
    movq %rdx, %rax
    leaq (%rax,%r14,8), %rax    # A + i*8
    addsd (%rax), %xmm0         # + A[i]
    movq %rdx, %rax
    leaq 8(%rax,%r14,8), %rax   # A + (i+1)*8
    addsd (%rax), %xmm0         # + A[i+1]
    mulsd %xmm8, %xmm0          # * 1/3
    movq %rcx, %rax
    leaq (%rax,%r14,8), %rax    # B + i*8
    movsd %xmm0, (%rax)
    incq %r14
    cmpq %r13, %r14
    jle .Lscalar_B_loop
.Lend_first_loop:

    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # Same structure but source = B, dest = A
    movq $1, %r14               # i = 1
    # Vector loop
    movq %r13, %r15
    subq $3, %r15               # n-5
    cmpq %r15, %r14
    jg .Lscalar_A
.Lvector_A:
    # left = B + (i-1)*8
    movq %rcx, %rax
    leaq -8(%rax,%r14,8), %rax
    vmovupd (%rax), %ymm0
    # center = B + i*8
    movq %rcx, %rax
    leaq (%rax,%r14,8), %rax
    vmovupd (%rax), %ymm1
    # right = B + (i+1)*8
    movq %rcx, %rax
    leaq 8(%rax,%r14,8), %rax
    vmovupd (%rax), %ymm2

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm8, %ymm0, %ymm0

    # store to A + i*8
    movq %rdx, %rax
    leaq (%rax,%r14,8), %rax
    vmovupd %ymm0, (%rax)

    addq $4, %r14
    movq %r13, %r15
    subq $3, %r15               # n-5
    cmpq %r15, %r14
    jle .Lvector_A

.Lscalar_A:
    cmpq %r13, %r14
    jg .Lend_second_loop
.Lscalar_A_loop:
    # scalar compute A[i] from B
    movq %rcx, %rax
    leaq -8(%rax,%r14,8), %rax
    movsd (%rax), %xmm0
    movq %rcx, %rax
    leaq (%rax,%r14,8), %rax
    addsd (%rax), %xmm0
    movq %rcx, %rax
    leaq 8(%rax,%r14,8), %rax
    addsd (%rax), %xmm0
    mulsd %xmm8, %xmm0
    movq %rdx, %rax
    leaq (%rax,%r14,8), %rax
    movsd %xmm0, (%rax)
    incq %r14
    cmpq %r13, %r14
    jle .Lscalar_A_loop
.Lend_second_loop:

    # Decrement outer counter
    decq %r12
    jnz .Louter_loop

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
.size jacobi1d, .-jacobi1d
