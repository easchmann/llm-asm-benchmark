# void popcount(long n, const unsigned long *a, long *counts)
#
# Computes popcount for each of the n 64-bit elements of a[] and stores
# the results (0..64) into counts[], one per element.
#
# Algorithm: classic SWAR (SIMD-within-a-register) popcount applied to
# each 64-bit value in turn:
#   v = v - ((v >> 1) & 0x5555555555555555)              2-bit field counts
#   v = (v & 0x3333333333333333) + ((v >> 2) & 0x33...)  4-bit field counts
#   v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F              byte counts
#   v = (v * 0x0101010101010101) >> 56                   total in top byte
#
# The scalar shift-and-mask method is used because POPCNT is not part of
# SSE2/AVX/AVX2. All shifts are logical so the top bit of a[i] is counted.

    .text

    .globl popcount
    .type  popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    movabs $0x5555555555555555, %r8     # pairs mask
    movabs $0x3333333333333333, %r9     # nibbles mask
    movabs $0x0F0F0F0F0F0F0F0F, %r10    # bytes mask
    movabs $0x0101010101010101, %r11    # sum multiplier

.Lloop:
    test %rdi, %rdi
    jz    .Ldone

    mov  (%rsi), %rax                  # v = a[i]

    # 2-bit counts: v = v - ((v >> 1) & M55)
    mov  %rax, %rcx
    shr  $1,   %rcx
    and  %r8,  %rcx
    sub  %rcx, %rax

    # 4-bit counts: v = (v & M33) + ((v >> 2) & M33)
    mov  %rax, %rcx
    shr  $2,   %rcx
    and  %r9,  %rax
    and  %r9,  %rcx
    add  %rcx, %rax

    # byte counts: v = (v + (v >> 4)) & M0F
    mov  %rax, %rcx
    shr  $4,   %rcx
    add  %rcx, %rax
    and  %r10, %rax

    # total: v = (v * M01) >> 56  (top byte of the widened sum)
    imul %r11, %rax
    shr  $56,  %rax

    mov  %rax, (%rdx)                  # counts[i] = popcount(a[i])

    add  $8, %rsi
    add  $8, %rdx
    dec  %rdi
    jnz  .Lloop

.Ldone:
    ret

    .size popcount, .-popcount

    # mark stack as non-executable
    .section .note.GNU-stack,"",@progbits
