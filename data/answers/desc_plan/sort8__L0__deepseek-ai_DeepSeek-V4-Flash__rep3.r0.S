    .text
    .globl sort8

sort8:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    # Number of blocks = n / 8
    movq    %rdi, %rax
    shrq    $3, %rax              # rax = n / 8

    # Use rbx for block pointer offset count, r12 for inner loop counter
    xorl    %ebx, %ebx            # block index offset (in elements*8)

.Louter:
    testq   %rax, %rax
    jz      .Ldone

    # Compute v = a + (block_index * 8 * 8) = a + offset_bytes
    # We will keep rbx = offset in bytes for current block
    movq    %rsi, %r13            # r13 = base pointer
    addq    %rbx, %r13            # r13 = v

    # Iterate over 19 compare-swap steps
    xorl    %r12d, %r12d          # c = 0
.Linner:
    # Load NET[c] pair
    # NET is in .rodata, but we'll embed the table inline to avoid extra loads
    # Use table addresses via rip-relative addressing
    leaq    NET(%rip), %r14
    movslq  (%r14,%r12,8), %r15   # r15 = NET[c][0] (int to int64)
    movslq  4(%r14,%r12,8), %rcx  # rcx = NET[c][1]

    # Load values a[v[net0]] and a[v[net1]]
    movq    (%r13,%r15,8), %rdx   # lo = v[i]
    movq    (%r13,%rcx,8), %r8    # hi = v[j]

    # Compare and swap if lo > hi
    cmpq    %r8, %rdx
    jle     .Lno_swap

    # swap
    movq    %r8, (%r13,%r15,8)
    movq    %rdx, (%r13,%rcx,8)

.Lno_swap:
    incq    %r12
    cmpq    $19, %r12
    jl      .Linner

    # Advance block offset: 8 longs * 8 bytes = 64 bytes
    addq    $64, %rbx
    decq    %rax
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
NET:
    .int 0, 1
    .int 2, 3
    .int 4, 5
    .int 6, 7
    .int 0, 2
    .int 1, 3
    .int 4, 6
    .int 5, 7
    .int 1, 2
    .int 5, 6
    .int 0, 4
    .int 3, 7
    .int 1, 5
    .int 2, 6
    .int 1, 4
    .int 3, 6
    .int 2, 4
    .int 3, 5
    .int 3, 4
