.globl scal
.text
.type scal, @function

scal:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register setup:
    # rdi = n, rsi = x, xmm0 = a
    movq %rdi, %rbx        # rbx = n (loop counter for main)
    movq %rsi, %r12        # r12 = pointer to x

    # Compute main loop count: rbp = n / 4, r13 = n % 4
    movq %rbx, %rax
    xorl %edx, %edx
    movq $4, %rcx
    divq %rcx              # rax = n/4, rdx = n%4
    movq %rax, %rbp        # rbp = full vector iterations
    movq %rdx, %r13        # r13 = remainder

    # Broadcast scalar a to 4 doubles in YMM register
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a, a, a, a]

    # Main AVX loop: process 4 elements at a time
    xorl %r14d, %r14d      # r14 = loop index for vector loop
    testq %rbp, %rbp
    jz .Lremainder_start

.Lvector_loop:
    # Load 4 doubles from x + r14*32
    vmovupd (%r12,%r14,8), %ymm2   # load 4 doubles (32 bytes)
    vmulpd  %ymm1, %ymm2, %ymm2    # multiply each by a
    vmovupd %ymm2, (%r12,%r14,8)   # store back

    addq $4, %r14           # advance index by 4 elements
    decq %rbp
    jnz .Lvector_loop

.Lremainder_start:
    # Handle remainder: r13 elements (0-3)
    testq %r13, %r13
    jz .Ldone

    # Calculate address for remainder: x + r14*8 (after vector loop) 
    # r14 holds the index past the last full vector group
    # Offset = r14 * 8 bytes
    movq %r14, %rax
    shlq $3, %rax           # multiply by 8
    addq %r12, %rax         # rax = address of remainder start

    xorl %r15d, %r15d       # r15 = remainder loop index
.Lrem_loop:
    movsd (%rax,%r15,8), %xmm2    # load scalar double
    mulsd %xmm0, %xmm2            # multiply by a
    movsd %xmm2, (%rax,%r15,8)    # store back

    incq %r15
    cmpq %r13, %r15
    jl .Lrem_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %rbp
    popq %r12
    popq %rbx
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
