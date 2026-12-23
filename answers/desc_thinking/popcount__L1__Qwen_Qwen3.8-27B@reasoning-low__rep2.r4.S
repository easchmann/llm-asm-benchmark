    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12            # r12 = n (loop counter)
    movabs  $0x5555555555555555, %r13
    movabs  $0x3333333333333333, %r14
    movabs  $0x0F0F0F0F0F0F0F0F, %rbx

.Lloop:
    movq    (%rsi), %rax

    # Step 1: sum adjacent bit pairs
    movq    %rax, %rcx
    andq    %r13, %rcx
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r13, %r8
    addq    %r8, %rcx

    # Step 2: sum adjacent nibble-halves (groups of 4)
    movq    %rcx, %rax
    andq    %r14, %rax
    movq    %rcx, %r8
    shrq    $2, %r8
    andq    %r14, %r8
    addq    %r8, %rax

    # Step 3: sum nibbles (bytes)
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %rbx, %rax

    # Step 4: sum bytes (16-bit groups)
    movq    %rax, %r8
    shrq    $8, %r8
    addq    %r8, %rax

    # Step 5: sum 16-bit groups (32-bit)
    movq    %rax, %r8
    shrq    $16, %r8
    addq    %r8, %rax

    # Step 6: sum 32-bit groups (64-bit)
    movq    %rax, %r8
    shrq    $32, %r8
    addq    %r8, %rax
    andq    $0x3F, %rax

    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r12
    jnz     .Lloop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
