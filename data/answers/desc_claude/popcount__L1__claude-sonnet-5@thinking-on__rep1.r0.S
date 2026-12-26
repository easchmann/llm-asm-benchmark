.text
.globl popcount
.type popcount,@function

popcount:
    # rdi = n, rsi = a, rdx = counts
    xorq    %rcx, %rcx            # index i = 0

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movq    (%rsi,%rcx,8), %rax   # load a[i]

    # popcount(rax) using bit-trick (no POPCNT instruction needed)
    movq    %rax, %r8
    shrq    $1, %r8
    movq    $0x5555555555555555, %r9
    andq    %r9, %r8
    subq    %r8, %rax

    movq    $0x3333333333333333, %r9
    movq    %rax, %r8
    andq    %r9, %r8
    shrq    $2, %rax
    andq    %r9, %rax
    addq    %r8, %rax

    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    movq    $0x0f0f0f0f0f0f0f0f, %r9
    andq    %r9, %rax

    movq    $0x0101010101010101, %r9
    imulq   %r9, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx,%rcx,8)   # store counts[i]

    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret

.size popcount, .-popcount
