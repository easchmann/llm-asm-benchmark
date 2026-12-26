    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V ABI):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # We need to zero-initialize hist[0..nbins-1]
    # %rcx = hist, %rdx = nbins
    # Use a memset-like loop to zero out hist

    # Check if nbins == 0 (though problem says nbins >= 1)
    testq %rdx, %rdx
    jz 1f

    # Zero out hist: loop nbins times
    movq %rdx, %r14          # r14 = nbins (counter)
    movq %rcx, %r13          # r13 = current pointer in hist

1:
    testq %r14, %r14
    jz 2f

    movq $0, (%r13)
    addq $8, %r13
    decq %r14
    jmp 1b

2:
    # Now hist is zeroed. r13 points to hist + nbins*8, r14 = 0
    # Reset for main loop

    # %rdi = n (loop counter)
    # %rsi = data pointer
    # %rcx = hist base pointer

    testq %rdi, %rdi
    jz 3f              # if n == 0, skip to epilogue

    # Main loop: process each element in data
loop:
    # Load b = data[i]
    movq (%rsi), %r12

    # Advance data pointer
    addq $8, %rsi

    # Compute address of hist[b]
    # hist[b] is at hist + b*8
    leaq (%rcx, %r12, 8), %r13

    # Load current histogram count, increment, store back
    movq (%r13), %r14
    incq %r14
    movq %r14, (%r13)

    # Decrement counter
    decq %rdi
    jnz loop

3:
    # Epilogue
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size histogram, .-histogram
