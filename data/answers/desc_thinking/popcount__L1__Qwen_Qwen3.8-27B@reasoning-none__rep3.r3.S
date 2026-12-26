    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %rbx
    pushq %rcx

    movq %rdi, %rcx          # n
    movq %rsi, %r12          # a
    movq %rdx, %rbx          # counts

    movq $0, %r8             # index i
    jmp .Lloop

.Lloop:
    # Load a[i]
    movq (%r12,%r8,8), %rax

    # popcount %rax into %rax
    # Using the standard bit-manipulation algorithm:
    # Step 1: rax = rax - (rax >> 1) & 0x5555555555555555
    # Step 2: rax = (rax & 0x3333333333333333) + ((rax >> 2) & 0x3333333333333333)
    # Step 3: rax = (rax + (rax >> 4)) & 0x0f0f0f0f0f0f0f0f
    # Step 4: rax = rax * 0x0101010101010101
    # Step 5: rax >>= 56

    # Step 1
    movq %rax, %r9
    shrq $1, %r9
    andq $0x5555555555555555, %r9
    subq %r9, %rax

    # Step 2
    movq %rax, %r9
    shrq $2, %r9
    andq $0x3333333333333333, %r9
    andq $0x3333333333333333, %rax
    addq %r9, %rax

    # Step 3
    movq %rax, %r9
    shrq $4, %r9
    addq %r9, %rax
    andq $0x0f0f0f0f0f0f0f0f, %rax

    # Step 4: multiply by 0x0101010101010101
    # Since we can't use immediate with mul, we need to load into a register
    movq $0x0101010101010101, %r10
    mulq %r10

    # Step 5
    shrq $56, %rax

    movq %rax, (%rbx,%r8,8)  # counts[i] = popcount

    incq %r8
    cmpq %rcx, %r8
    jl .Lloop

    popq %rcx
    popq %rbx
    popq %r12
    movq %rbp, %rsp
    popq %rbp
    ret

    .size popcount, .-popcount
