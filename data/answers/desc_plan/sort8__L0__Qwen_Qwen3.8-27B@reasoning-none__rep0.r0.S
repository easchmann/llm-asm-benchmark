    .file   "sort8.s"
    .text
    .globl  sort8
    .type   sort8, @function

# NET indices: 19 pairs of (i, j)
    .section .rodata
    .align 4
.LC0:
    .long   0, 1, 2, 3, 4, 5, 6, 7
    .long   0, 2, 1, 3, 4, 6, 5, 7
    .long   1, 2, 5, 6
    .long   0, 4, 3, 7, 1, 5, 2, 6
    .long   1, 4, 3, 6
    .long   2, 4, 3, 5, 3, 4

    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # %rdi = n, %rsi = a
    # Outer loop: for (g = 0; g < n; g += 8)
    # We'll use %rdi as the remaining count, and %rbx as current block pointer
    movq    %rsi, %rbx        # %rbx = a + g (current block start)
    # %rdi = n (number of elements remaining)

.Louter:
    # Process one block of 8 elements starting at %rbx
    # Inner loop: for c = 0; c < 19; c++
    movl    $0, %r12d         # c = 0

.Linner:
    # Load indices i and j from NET table
    # NET is 19 pairs = 38 longs
    # Address: .LC0 + c * 2 * 4 = .LC0 + c * 8
    leaq    (.LC0)(%r12, 8), %r14
    movl    (%r14), %r13d     # i
    movl    4(%r14), %r15d    # j

    # Compute addresses: v[i] and v[j]
    # v[i] = %rbx + i * 8
    leaq    (%rbx, %r13, 8), %r14   # addr_i
    leaq    (%rbx, %r15, 8), %r13   # addr_j

    # Load lo and hi
    movq    (%r14), %r12      # lo = v[i]
    movq    (%r13), %rax      # hi = v[j]

    # Compare and swap if lo > hi
    cmpq    %rax, %r12
    jle     .Lnoswap
    # Swap: v[i] = hi, v[j] = lo
    movq    %rax, (%r14)
    movq    %r12, (%r13)
    jmp     .Lcont
.Lnoswap:
.Lcont:
    # Next c
    addl    $1, %r12d
    cmpl    $19, %r12d
    jne     .Linner

    # Move to next block
    addq    $64, %rbx         # 8 elements * 8 bytes = 64 bytes
    subq    $8, %rdi
    cmpq    $0, %rdi
    jg      .Louter

    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
