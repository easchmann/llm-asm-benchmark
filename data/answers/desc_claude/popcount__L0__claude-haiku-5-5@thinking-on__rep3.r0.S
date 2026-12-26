    .text
    .globl popcount
    .type  popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %rcx, %rcx                  # i = 0

.Lloop:
    movq    (%rsi,%rcx,8), %rax         # v = a[i]

    # Step 1: each 2-bit field = count of its bits
    movq    %rax, %r8
    shrq    $1, %r8
    movabsq $0x5555555555555555, %r9
    andq    %r9, %r8
    subq    %r8, %rax                   # v -= (v >> 1) & 0x55..

    # Step 2: each 4-bit field = count of its bits
    movabsq $0x3333333333333333, %r8
    movq    %rax, %r9
    andq    %r8, %r9                    # v & 0x33..
    shrq    $2, %rax
    andq    %r8, %rax                   # (v >> 2) & 0x33..
    addq    %r9, %rax

    # Step 3: each byte = count of its bits
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r8
    andq    %r8, %rax

    # Step 4: sum all bytes into the top byte
    movabsq $0x0101010101010101, %r8
    imulq   %r8, %rax
    shrq    $56, %rax                   # c = popcount(v)

    movq    %rax, (%rdx,%rcx,8)         # counts[i] = c
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
