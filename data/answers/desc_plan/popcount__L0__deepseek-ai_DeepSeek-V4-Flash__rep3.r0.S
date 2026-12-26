.globl popcount
.type popcount, @function
popcount:
    pushq %rbx
    pushq %r12

    # Save original n for tail count
    movq %rdi, %r12

    # Vectorized loop: process 4 elements at a time
    movq %rdi, %rcx
    shrq $2, %rcx          # vector_count = n / 4
    je .tail_loop

    # Main vector loop
    .align 16
.Lvector_loop:
    vmovdqu (%rsi), %ymm0       # load 4 unsigned longs

    # Extract lanes and popcount
    vmovq %xmm0, %rax
    popcnt %rax, %rax
    vpextrq $1, %xmm0, %rbx
    popcnt %rbx, %rbx
    vextracti128 $1, %ymm0, %xmm1
    vmovq %xmm1, %r9
    popcnt %r9, %r9
    vpextrq $1, %xmm1, %r10
    popcnt %r10, %r10

    # Store results
    movq %rax, (%rdx)
    movq %rbx, 8(%rdx)
    movq %r9, 16(%rdx)
    movq %r10, 24(%rdx)

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx

    decq %rcx
    jne .Lvector_loop

    # Scalar tail: remaining = n % 4
.tail_loop:
    movq %r12, %rcx
    andq $3, %rcx
    je .done

.Lscalar_loop:
    movq (%rsi), %rax
    xorl %r8d, %r8d          # c = 0
.Lbit_loop:
    testq %rax, %rax
    je .store_count
    leaq -1(%rax), %r9
    andq %r9, %rax
    incq %r8
    jmp .Lbit_loop

.store_count:
    movq %r8, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jne .Lscalar_loop

.done:
    popq %r12
    popq %rbx
    ret
.size popcount, .-popcount
