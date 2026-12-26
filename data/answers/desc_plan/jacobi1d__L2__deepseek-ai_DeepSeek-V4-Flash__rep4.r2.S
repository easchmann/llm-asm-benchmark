.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

.section .rodata
.align 8
.Lc_one_third:
    .double 0.3333333333333333
.text

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move args to callee-saved
    movq %rdi, %rbp          # tsteps
    movq %rsi, %rbx          # n
    movq %rdx, %r12          # A base
    movq %rcx, %r13          # B base

    # Load 1/3 constant into xmm15
    movsd .Lc_one_third(%rip), %xmm15

    # r14 = n-2 (interior count)
    movq %rbx, %r14
    subq $2, %r14

    # Outer loop counter
    xorl %r15d, %r15d

.Louter_loop:
    cmpq %r15, %rbp
    jle .Ldone

    # === Pass 1: B from A ===
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1 to n-2
    leaq 8(%r12), %r8       # A_src = A+1 (points to A[1])
    leaq 8(%r13), %r9       # B_dst = B+1 (points to B[1])

    movq %r14, %rax         # interior count
    testq %rax, %rax
    jz .Lpass2_start        # no interior elements, skip to pass 2

.Lscalar_B:
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r8), %xmm0    # A[i-1]
    addsd (%r8), %xmm0      # + A[i]
    addsd 8(%r8), %xmm0     # + A[i+1]
    mulsd %xmm15, %xmm0     # / 3
    movsd %xmm0, (%r9)      # store B[i]
    
    addq $8, %r8
    addq $8, %r9
    decq %rax
    jnz .Lscalar_B

.Lpass2_start:
    # === Pass 2: A from B ===
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1 to n-2
    leaq 8(%r13), %r8       # B_src = B+1 (points to B[1])
    leaq 8(%r12), %r9       # A_dst = A+1 (points to A[1])

    movq %r14, %rax         # interior count
    testq %rax, %rax
    jz .Louter_inc          # no interior elements, skip to outer increment

.Lscalar_A:
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%r8), %xmm0    # B[i-1]
    addsd (%r8), %xmm0      # + B[i]
    addsd 8(%r8), %xmm0     # + B[i+1]
    mulsd %xmm15, %xmm0     # / 3
    movsd %xmm0, (%r9)      # store A[i]
    
    addq $8, %r8
    addq $8, %r9
    decq %rax
    jnz .Lscalar_A

.Louter_inc:
    incq %r15
    jmp .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
