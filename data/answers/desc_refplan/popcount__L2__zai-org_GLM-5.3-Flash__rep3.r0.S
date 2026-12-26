# void popcount(long n, const unsigned long *a, long *counts)
# counts_i = popcount(a_i) for 0 <= i < n
# System V ABI: n in rdi, a in rsi, counts in rdx

.text
.globl popcount
.type popcount, @function
popcount:
    movq    $0x5555555555555555, %r8     # mask for 2-bit field counts
    movq    $0x3333333333333333, %r9     # mask for 4-bit field counts
    movq    $0x0F0F0F0F0F0F0F0F, %r10    # mask for 8-bit field counts
    movq    $0x0101010101010101, %r11    # summing multiplier

.Lloop:
    testq   %rdi, %rdi
    jz      .Ldone

    movq    (%rsi), %rax                 # v = a[i]

    # v = v - ((v >> 1) & 0x5555...)
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax                   # 2-bit counts in each 2-bit field

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq    %rax, %rcx
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax                   # 4-bit counts in each 4-bit field

    # v = (v + (v >> 4)) & 0x0F0F...
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax                   # 8-bit counts in each 8-bit byte

    # v = (v * 0x0101...) >> 56 : top byte sums all 8 bytes = total popcount
    imulq   %r11, %rax
    shrq    $56, %rax                    # logical shift, result 0..64

    movq    %rax, (%rdx)                 # counts[i] = result

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
.size popcount, .-popcount
.section .note.GNU-stack,"",@progbits
