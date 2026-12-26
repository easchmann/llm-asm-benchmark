# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in rdi, a in rsi, counts in rdx
# GNU assembler, AT&T syntax

.text
.globl popcount
.type popcount, @function
popcount:
    # Load masks once
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0F0F0F0F0F0F0F0F, %r10
    movabs  $0x0101010101010101, %r11

.Lloop:
    mov     (%rsi), %rax            # v = a[i]

    # v = v - ((v >> 1) & 0x5555...)   -> 2-bit counts
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...) -> 4-bit counts
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rax
    and     %r9, %rcx
    add     %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F... -> byte counts
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax

    # v = (v * 0x0101...) >> 56 -> total popcount in low byte
    imul    %r11, %rax
    shr     $56, %rax

    mov     %rax, (%rdx)            # counts[i] = c

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lloop

    ret
.size popcount, .-popcount
