    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V ABI):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # All registers used are caller-saved, so no prologue/epilogue needed
    # beyond the return.

    # Use %rdi as the loop counter (n iterations)
    # %rsi is the data pointer
    # %rcx is the hist base pointer

    testq %rdi, %rdi
    jz 1f              # if n == 0, skip to end

loop:
    # Load b = data[i]
    movq (%rsi), %r8

    # Advance data pointer
    addq $8, %rsi

    # Compute address of hist[b]
    # hist[b] is at hist + b*8
    leaq (%rcx, %r8, 8), %r9

    # Load current histogram count, increment, store back
    movq (%r9), %r10
    incq %r10
    movq %r10, (%r9)

    # Decrement counter
    decq %rdi
    jnz loop

1:
    ret
    .size histogram, .-histogram
