# popcount: For each element in a[0..n-1], count the set bits and store in counts[0..n-1]
# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = a
#   %rdx = counts

.text
.globl popcount
.type popcount, @function

popcount:
    movq    %rdi, %rax          # rax = n
    testq   %rax, %rax
    je      .Ldone              # if n == 0, return

.Lloop:
    movq    (%rsi), %rbx        # load a[i]

    # Compute popcount of rbx using standard bit manipulation

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq    %rbx, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rbx

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    %rbx, %rcx
    andq    $0x3333333333333333, %rbx
    shrq    $2, %rcx
    andq    $0x3333333333333333, %rcx
    addq    %rcx, %rbx

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rbx, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rbx
    andq    $0x0F0F0F0F0F0F0F0F, %rbx

    # Step 4: Sum the 8 nibbles by multiplying by 0x0101010101010101 and taking top byte
    movq    $0x0101010101010101, %rcx
    mulq    %rcx
    # After mulq, rdx:rax contains the 128-bit product
    # The popcount is in the top byte of rdx
    movq    %rdx, %rcx
    shrq    $56, %rcx
    # rcx now holds the popcount (0-64)

    movq    %rcx, (%rdx)        # store count in counts[i]

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $-1, %rax
    jne     .Lloop

.Ldone:
    ret

.size popcount, .-popcount
