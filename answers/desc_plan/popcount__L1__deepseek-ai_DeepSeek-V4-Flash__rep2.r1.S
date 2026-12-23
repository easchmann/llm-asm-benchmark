    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # Save original arguments
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = a (original pointer)
    movq %rdx, %r13          # r13 = counts (original pointer)

    # Set up loop variables
    xorl %edi, %edi          # rdi = i = 0
    movq %rbx, %rcx          # rcx = n
    andq $-8, %rcx           # rcx = n rounded down to multiple of 8

    # Pointers for actual processing
    movq %r12, %rsi          # rsi = current a pointer
    movq %r13, %rdx          # rdx = current counts pointer

    # Main loop: process 8 elements at a time
.Lmain_loop:
    cmpq %rcx, %rdi
    jge .Ltail

    # Load 8 elements (4 per ymm register)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # Process first 4 elements from ymm0
    vpextrq $0, %ymm0, %rax   # lane 0 -> rax
    popcntq %rax, %rax
    movq %rax, (%rdx)

    vpextrq $1, %ymm0, %rax   # lane 1 -> rax
    popcntq %rax, %rax
    movq %rax, 8(%rdx)

    vpextrq $2, %ymm0, %rax   # lane 2 -> rax
    popcntq %rax, %rax
    movq %rax, 16(%rdx)

    vpextrq $3, %ymm0, %rax   # lane 3 -> rax
    popcntq %rax, %rax
    movq %rax, 24(%rdx)

    # Process next 4 elements from ymm1
    vpextrq $0, %ymm1, %rax   # lane 0 -> rax
    popcntq %rax, %rax
    movq %rax, 32(%rdx)

    vpextrq $1, %ymm1, %rax   # lane 1 -> rax
    popcntq %rax, %rax
    movq %rax, 40(%rdx)

    vpextrq $2, %ymm1, %rax   # lane 2 -> rax
    popcntq %rax, %rax
    movq %rax, 48(%rdx)

    vpextrq $3, %ymm1, %rax   # lane 3 -> rax
    popcntq %rax, %rax
    movq %rax, 56(%rdx)

    # Advance pointers and index
    addq $64, %rsi
    addq $64, %rdx
    addq $8, %rdi

    jmp .Lmain_loop

.Ltail:
    # Compute remaining count = n - i
    movq %rbx, %rcx
    subq %rdi, %rcx

    # If no remaining elements, done
    testq %rcx, %rcx
    jz .Ldone

    # Try to process 4 elements at once if we have at least 4 left
    cmpq $4, %rcx
    jl .Lscalar_tail

    # Process 4 elements using SSE (load 4 qwords into xmm0)
    movdqu (%rsi), %xmm0
    pextrq $0, %xmm0, %rax
    popcntq %rax, %rax
    movq %rax, (%rdx)

    pextrq $1, %xmm0, %rax
    popcntq %rax, %rax
    movq %rax, 8(%rdx)

    pextrq $2, %xmm0, %rax
    popcntq %rax, %rax
    movq %rax, 16(%rdx)

    pextrq $3, %xmm0, %rax
    popcntq %rax, %rax
    movq %rax, 24(%rdx)

    addq $32, %rsi
    addq $32, %rdx
    addq $4, %rdi
    subq $4, %rcx

.Lscalar_tail:
    # Process remaining 0..3 elements scalar
.Lscalar_loop:
    testq %rcx, %rcx
    jz .Ldone

    movq (%rsi), %rax
    popcntq %rax, %rax
    movq %rax, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    incq %rdi
    decq %rcx
    jmp .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size popcount, .-popcount
