# x86-64 Linux, System V ABI
# GNU assembler, AT&T syntax

.text
.globl dot
.type dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y
    # Return value in xmm0

    # n is at least 1

    # Use SSE2 for scalar operations
    # Load n into rcx as loop counter
    movl    %edi, %ecx

    # Zero out the accumulator
    xorps   %xmm0, %xmm0

.Lloop:
    # Load x[i]
    movsd   8*(%rsi, %rcx, 8), %xmm1
    # Load y[i]
    movsd   8*(%rdx, %rcx, 8), %xmm2
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to accumulator
    addsd   %xmm1, %xmm0
    # Increment
    incq    %rcx
    # Decrement counter
    decq    %rcx
    jne     .Lloop

    ret

.size dot, .-dot

.section .note.GNU-stack,"",@progbits
