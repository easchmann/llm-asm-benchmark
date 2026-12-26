.globl jacobi1d
.section .rodata
.align 8
one_third:
    .double 0.3333333333333333

.text
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r15          # tsteps
    movq %rsi, %r14          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B

    # Load broadcast of 1/3 into ymm3 (vector) and xmm4 (scalar)
    vbroadcastsd one_third(%rip), %ymm3
    movsd one_third(%rip), %xmm4

outer_loop:
    testq %r15, %r15
    jz done

    # ---- Loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    # Scalar i=1
    movsd 0(%r12), %xmm0          # A[0]
    addsd 8(%r12), %xmm0          # + A[1]
    addsd 16(%r12), %xmm0         # + A[2]
    mulsd %xmm4, %xmm0
    movsd %xmm0, 8(%r13)          # B[1]

    # If n-2 <= 1 (i.e., n<=3), skip vector and extra scalar loop
    movq %r14, %rax
    subq $3, %rax                 # n-3 = max vector i such that i+3 <= n-2 → i<=n-5? Actually check later
    # For vector loop: i starts at 2, condition i < n-4 (i.e., i+3 <= n-2 → i <= n-5)
    cmpq $5, %r14
    jl loop1_scalar_tail

    movq $2, %rbx                 # i = 2
vector_loop1:
    # Check i+3 <= n-2 → i <= n-5
    movq %r14, %rax
    subq $5, %rax                 # max_i = n-5
    cmpq %rax, %rbx
    jg loop1_scalar_tail

    # Load A[i-1], A[i], A[i+1] vectors (4 elements each)
    movq %rbx, %rcx
    shlq $3, %rcx                 # i*8
    leaq -8(%r12,%rcx), %rsi      # A + (i-1)*8
    vmovupd (%rsi), %ymm0         # A[i-1]..A[i+2]
    vmovupd 8(%rsi), %ymm1        # A[i]..A[i+3]
    vmovupd 16(%rsi), %ymm2       # A[i+1]..A[i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0

    # Store to B[i]..B[i+3]
    leaq (%r13,%rcx), %rdx        # B + i*8
    vmovupd %ymm0, (%rdx)

    addq $4, %rbx                 # i += 4
    jmp vector_loop1

loop1_scalar_tail:
    # Scalar loop from current i (or 1 if we skipped) to n-2
    # If we skipped vector entirely, start at i=2? No, we already did i=1.
    # After vector, %rbx points to next i to process; if skipped, set to 2
    cmpq $2, %rbx
    jge scalar_loop1_start
    movq $2, %rbx
scalar_loop1_start:
    movq %r14, %rax
    subq $2, %rax                 # max_i = n-2
    cmpq %rax, %rbx
    jg loop2_start

scalar_loop1_body:
    movq %rbx, %rcx
    shlq $3, %rcx                 # i*8
    leaq -8(%r12,%rcx), %rsi      # A + (i-1)*8
    movsd (%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd 16(%rsi), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%r13,%rcx)      # B[i]

    incq %rbx
    cmpq %rax, %rbx
    jle scalar_loop1_body

loop2_start:
    # ---- Loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
    # Scalar i=1
    movsd 0(%r13), %xmm0          # B[0]
    addsd 8(%r13), %xmm0          # + B[1]
    addsd 16(%r13), %xmm0         # + B[2]
    mulsd %xmm4, %xmm0
    movsd %xmm0, 8(%r12)          # A[1]

    cmpq $5, %r14
    jl loop2_scalar_tail

    movq $2, %rbx                 # i = 2
vector_loop2:
    movq %r14, %rax
    subq $5, %rax
    cmpq %rax, %rbx
    jg loop2_scalar_tail

    movq %rbx, %rcx
    shlq $3, %rcx
    leaq -8(%r13,%rcx), %rsi      # B + (i-1)*8
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd 16(%rsi), %ymm2

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0

    leaq (%r12,%rcx), %rdx        # A + i*8
    vmovupd %ymm0, (%rdx)

    addq $4, %rbx
    jmp vector_loop2

loop2_scalar_tail:
    cmpq $2, %rbx
    jge scalar_loop2_start
    movq $2, %rbx
scalar_loop2_start:
    movq %r14, %rax
    subq $2, %rax
    cmpq %rax, %rbx
    jg outer_loop_end

scalar_loop2_body:
    movq %rbx, %rcx
    shlq $3, %rcx
    leaq -8(%r13,%rcx), %rsi      # B + (i-1)*8
    movsd (%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd 16(%rsi), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%r12,%rcx)      # A[i]

    incq %rbx
    cmpq %rax, %rbx
    jle scalar_loop2_body

outer_loop_end:
    decq %r15
    jmp outer_loop

done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
