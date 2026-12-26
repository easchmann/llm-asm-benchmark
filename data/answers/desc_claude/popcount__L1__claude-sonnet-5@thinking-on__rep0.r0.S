    .text
    .globl popcount
    .type popcount,@function

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax          # i = 0

.Lloop:
    movq    (%rsi,%rax,8), %rcx # x = a[i]

    movq    %rcx, %r8
    shrq    $1, %r8
    movabsq $0x5555555555555555, %r9
    andq    %r9, %r8
    subq    %r8, %rcx           # x = x - ((x>>1) & 0x5555...)

    movabsq $0x3333333333333333, %r9
    movq    %rcx, %r8
    shrq    $2, %r8
    andq    %r9, %r8
    andq    %r9, %rcx
    addq    %r8, %rcx           # x = (x & m2) + ((x>>2) & m2)

    movq    %rcx, %r8
    shrq    $4, %r8
    addq    %r8, %rcx
    movabsq $0x0f0f0f0f0f0f0f0f, %r9
    andq    %r9, %rcx           # x = (x + (x>>4)) & m4

    movq    %rcx, %r8
    shrq    $8, %r8
    addq    %r8, %rcx

    movq    %rcx, %r8
    shrq    $16, %r8
    addq    %r8, %rcx

    movq    %rcx, %r8
    shrq    $32, %r8
    addq    %r8, %rcx

    andq    $0x7f, %rcx         # final byte-sum mask

    movq    %rcx, (%rdx,%rax,8) # counts[i] = popcount

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
