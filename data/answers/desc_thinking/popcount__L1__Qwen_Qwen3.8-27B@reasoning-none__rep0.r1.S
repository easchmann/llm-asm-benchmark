    .globl popcount
    .type popcount, @function

popcount:
    # System V calling convention:
    # rdi = n
    # rsi = a
    # rdx = counts
    #
    # For each i from 0 to n-1:
    #   counts[i] = popcount(a[i])

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi = n, rsi = a, rdx = counts
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = a
    movq    %rdx, %r14      # r14 = counts

    movq    $0, %rcx        # i = 0

.Lloop:
    # Load a[i]
    movq    (%r13, %rcx, 8), %rax

    # Popcount of rax (64-bit) using bit-spread algorithm
    # Step 1: count bits in adjacent pairs
    movq    %rax, %rbx
    shrq    $1, %rbx
    andq    $0x5555555555555555, %rbx
    subq    %rbx, %rax

    # Step 2: count bits in adjacent quadruples
    movq    %rax, %rbx
    andq    $0x3333333333333333, %rbx
    shrq    $2, %rax
    andq    $0x3333333333333333, %rax
    addq    %rbx, %rax

    # Step 3: count bits in adjacent bytes
    movq    %rax, %rbx
    shrq    $4, %rbx
    addq    %rbx, %rax
    andq    $0x0f0f0f0f0f0f0f0f, %rax

    # Step 4: sum all bytes
    imulq   $0x0101010101010101, %rax
    shrq    $56, %rax
    # rax now holds the popcount

    # Store to counts[i]
    movq    %rax, (%r14, %rcx, 8)

    # Increment i
    incq    %rcx

    # Check if i < n
    cmpq    %rcx, %r12
    jne     .Lloop

    # epilogue
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
