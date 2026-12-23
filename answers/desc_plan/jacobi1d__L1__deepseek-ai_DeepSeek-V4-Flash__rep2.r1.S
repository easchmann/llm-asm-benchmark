# jacobi1d.S
# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention: rdi=tsteps, rsi=n, rdx=A, rcx=B

.text
.globl jacobi1d

# Constants in .rodata
.section .rodata
.align 32
one_third:
    .double 0.333333333333333333333333333333333333

.text

# Register usage:
# rdi = tsteps (preserved across inner loops by using r15)
# rsi = n (preserved in r14)
# rbx = pointer to current A[i] (for first inner loop)
# rbp = pointer to current B[i] (for second inner loop)
# r12 = vector_count (n-2)/4
# r13 = remainder (n-2)%4
# r14 = n (saved copy)
# r15 = tsteps counter
# r10 = inner loop counter
# r11 = temp
# xmm0-15 / ymm0-15 available

# We use AVX with vector width W=4.

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r15          # r15 = tsteps
    movq %rsi, %r14          # r14 = n
    # rdx = A, rcx = B (keep as is for now)

    # Compute interior count = n-2
    leaq -2(%r14), %r10      # r10 = n-2

    # Compute vector_count and remainder for W=4
    movq %r10, %rax
    xorl %edx, %edx
    movq $4, %rcx
    divq %rcx                # rax = vector_count, rdx = remainder
    movq %rax, %r12          # r12 = vector_count
    movq %rdx, %r13          # r13 = remainder

    # Load 1/3 constant into ymm15 (broadcast)
    leaq one_third(%rip), %rax
    vbroadcastsd (%rax), %ymm15   # ymm15 = {1/3, 1/3, 1/3, 1/3}

    # Save original A and B pointers in callee-saved registers (r8, r9 are caller-saved, so use r14/r15? No, we already used them for n,tsteps)
    # Keep A in r12? No r12 is vector_count. We'll use r9 and r8 (they are caller-saved but we can use them since we don't call other functions)
    # Actually r8 and r9 are caller-saved but we don't call anything, so we can freely use them.
    movq %rdx, %r8           # r8 = original A pointer
    movq %rcx, %r9           # r9 = original B pointer

    # Outer loop over tsteps
    testq %r15, %r15
    jz .Ldone_all

.Louter_loop:
    # ======================
    # Inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1])/3 for i=1..n-2
    # Use rbx = pointer to A[i], i starts at 1
    leaq 8(%r8), %rbx        # rbx = A+8 (points to A[1])
    leaq 8(%r9), %rbp        # rbp = B+8 (points to B[1])

    # Check if vector_count > 0
    testq %r12, %r12
    jz .Lscalar_tail1

    # Vector loop for first inner pass (B from A)
    movq %r12, %r10          # r10 = vector_count
.Lvec_loop1:
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4] (4 elements each)
    vmovupd -8(%rbx), %ymm0   # ymm0 = A[i-1], A[i], A[i+1], A[i+2]
    vmovupd (%rbx), %ymm1     # ymm1 = A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 8(%rbx), %ymm2    # ymm2 = A[i+1], A[i+2], A[i+3], A[i+4]

    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = A[i-1]+A[i], A[i]+A[i+1], A[i+1]+A[i+2], A[i+2]+A[i+3]
    vaddpd %ymm2, %ymm0, %ymm0  # ymm0 = sum of three consecutive elements

    vmulpd %ymm15, %ymm0, %ymm0 # multiply by 1/3

    vmovupd %ymm0, (%rbp)       # store to B[i..i+3]

    addq $32, %rbx              # advance A pointer by 4 doubles
    addq $32, %rbp              # advance B pointer by 4 doubles
    decq %r10
    jnz .Lvec_loop1

.Lscalar_tail1:
    # Scalar tail for first inner loop: process remainder elements
    movq %r13, %r10
    testq %r10, %r10
    jz .Ldone_inner1

    # Load scalar 1/3 into xmm14 (or use memory)
    leaq one_third(%rip), %rax
    vmovsd (%rax), %xmm14

.Lscalar_loop1:
    movsd -8(%rbx), %xmm0    # A[i-1]
    addsd (%rbx), %xmm0      # + A[i]
    addsd 8(%rbx), %xmm0     # + A[i+1]
    mulsd %xmm14, %xmm0      # * 1/3
    movsd %xmm0, (%rbp)      # store to B[i]

    addq $8, %rbx
    addq $8, %rbp
    decq %r10
    jnz .Lscalar_loop1

.Ldone_inner1:
    # ======================
    # Inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1])/3 for i=1..n-2
    # Now A is in r8, B is in r9 (we need original pointers; r8 and r9 still hold them)
    leaq 8(%r9), %rbx        # rbx = B+8 (points to B[1])
    leaq 8(%r8), %rbp        # rbp = A+8 (points to A[1])

    # Vector loop for second inner pass (A from B)
    testq %r12, %r12
    jz .Lscalar_tail2

    movq %r12, %r10
.Lvec_loop2:
    vmovupd -8(%rbx), %ymm0   # B[i-1..i+2]
    vmovupd (%rbx), %ymm1     # B[i..i+3]
    vmovupd 8(%rbx), %ymm2    # B[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rbp)     # store to A[i..i+3]

    addq $32, %rbx
    addq $32, %rbp
    decq %r10
    jnz .Lvec_loop2

.Lscalar_tail2:
    movq %r13, %r10
    testq %r10, %r10
    jz .Ldone_inner2

    # xmm14 already holds 1/3 from previous scalar loop
    leaq one_third(%rip), %rax
    vmovsd (%rax), %xmm14

.Lscalar_loop2:
    movsd -8(%rbx), %xmm0    # B[i-1]
    addsd (%rbx), %xmm0      # + B[i]
    addsd 8(%rbx), %xmm0     # + B[i+1]
    mulsd %xmm14, %xmm0
    movsd %xmm0, (%rbp)      # store to A[i]

    addq $8, %rbx
    addq $8, %rbp
    decq %r10
    jnz .Lscalar_loop2

.Ldone_inner2:
    # Decrement tsteps loop counter
    decq %r15
    jnz .Louter_loop

.Ldone_all:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# Ensure section is properly terminated (optional, but good practice)
.section .note.GNU-stack,"",@progbits
