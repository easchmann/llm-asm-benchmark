.globl popcount
.type popcount, @function

popcount:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = a
    movq %rdx, %r14          # r14 = counts

    # Initialize pointers and counter
    xorl %r8d, %r8d          # i = 0
    movq %r13, %r9           # r9 = a
    movq %r14, %r10          # r10 = counts

    # Check if we can do vector processing (n >= 4)
    cmpq $4, %r12
    jb .tail                 # if n < 4, skip vector loop

    # Set up vector loop boundary: r15 = n - 3
    leaq -3(%r12), %r15

.vector_loop:
    # Check if i < n-3
    cmpq %r15, %r8
    jae .tail

    # Load 4 elements into ymm0
    vmovdqu (%r9), %ymm0

    # Extract and count each lane
    # Lane 0 (lowest) - use pextrq
    vpextrq $0, %xmm0, %rax
    popcntq %rax, %rax
    movq %rax, 0(%r10)

    # Lane 1
    vpextrq $1, %xmm0, %rbx
    popcntq %rbx, %rbx
    movq %rbx, 8(%r10)

    # Extract high 128 bits into xmm1
    vextracti128 $1, %ymm0, %xmm1

    # Lane 2
    vpextrq $0, %xmm1, %rcx
    popcntq %rcx, %rcx
    movq %rcx, 16(%r10)

    # Lane 3
    vpextrq $1, %xmm1, %rdx
    popcntq %rdx, %rdx
    movq %rdx, 24(%r10)

    # Advance pointers and counter
    addq $32, %r9
    addq $32, %r10
    addq $4, %r8
    jmp .vector_loop

.tail:
    # Handle remaining elements (n - i)
    cmpq %r12, %r8
    jae .done

.tail_loop:
    movq (%r9), %rax         # load v = a[i]
    xorl %ecx, %ecx          # c = 0
    testq %rax, %rax         # if v == 0, done
    jz .store

.count_loop:
    leaq -1(%rax), %rdx      # v-1
    andq %rdx, %rax          # v &= v-1
    incq %rcx                # c++
    testq %rax, %rax
    jnz .count_loop

.store:
    movq %rcx, (%r10)        # counts[i] = c
    addq $8, %r9             # advance a pointer
    addq $8, %r10            # advance counts pointer
    incq %r8                 # i++
    cmpq %r12, %r8
    jb .tail_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size popcount, .-popcount
