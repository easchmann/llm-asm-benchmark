# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n -> rdi, a -> rsi, counts -> rdx
# Uses the classic SWAR bit-counting algorithm on general-purpose
# registers (POPCNT is not part of SSE2/AVX/AVX2, and no other
# functions may be called).

.text
.globl popcount
.type popcount, @function
.align 16
popcount:
    # load 64-bit constants once
    movabsq $0x5555555555555555, %r8        # pairs mask
    movabsq $0x3333333333333333, %r9        # nibble-pairs mask
    movabsq $0x0F0F0F0F0F0F0F0F, %r10       # nibble mask
    movabsq $0x0101010101010101, %r11       # multiplier
.Lloop:
    testq %rdi, %rdi
    je     .Ldone

    movq (%rsi), %rax                      # v = a[i]

    # 2-bit field counts
    movq   %rax, %rcx
    shrq   $1, %rax
    andq   %r8, %rax
    subq   %rax, %rcx                      # v - ((v>>1) & 0x5555...)
    movq   %rcx, %rax

    # 4-bit field counts
    shrq   $2, %rax
    andq   %r9, %rax
    andq   %r9, %rcx
    addq   %rcx, %rax                      # (v & 0x3333...) + ((v>>2) & 0x3333...)

    # 8-bit field counts
    movq   %rax, %rcx
    shrq   $4, %rcx
    addq   %rcx, %rax                      # v + (v>>4)
    andq   %r10, %rax                      # & 0x0F0F...

    # sum bytes: multiply by 0x0101..., top byte holds the total
    imulq  %r11, %rax                      # v * 0x0101... (low 64 bits)
    shrq   $56, %rax                       # top byte = total popcount

    movq   %rax, (%rdx)                    # counts[i] = result

    addq   $8, %rsi
    addq   $8, %rdx
    decq   %rdi
    jmp    .Lloop
.Ldone:
    ret
.size popcount, .-popcount
