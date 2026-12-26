    .globl histogram
    .type histogram, @function

histogram:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Setup
    # r12 = data pointer
    # r13 = hist base pointer
    # r14 = counter (n)
    # rbx = scratch for index
    # r15 = scratch for current count

    movq %rsi, %r12        # r12 = data pointer
    movq %rcx, %r13        # r13 = hist base
    movq %rdi, %r14        # r14 = n

    testq %r14, %r14
    jz .Ldone

.Lloop:
    movq (%r12), %rbx      # rbx = data[i] (index)
    addq $8, %r12          # advance data pointer

    # hist[rbx] += 1
    # We can use a load-add-store sequence
    movq (%r13, %rbx, 8), %r15  # r15 = hist[index]
    addq $1, %r15               # r15 += 1
    movq %r15, (%r13, %rbx, 8)  # hist[index] = r15

    decq %r14
    jnz .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret

    .size histogram, .-histogram
