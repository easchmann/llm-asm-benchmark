    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    xor     %r10d, %r10d            # i = 0
    vpxor   %ymm0, %ymm0, %ymm0     # zero vector (used for masking)

.Lloop:
    cmp     %rdi, %r10              # if i >= n, done
    jge     .Ldone

    # Load one 64-bit element from a
    vmovq   (%rsi,%r10,8), %xmm1    # xmm1 = a[i]
    vpshufb .Lbyte_reverse(%rip), %xmm1, %xmm1  # reverse bytes for correct bit order? not needed; we'll use popcount instruction

    # Use the POPCNT instruction (SSE4.2 / later) on the scalar value
    mov     (%rsi,%r10,8), %rax     # rax = a[i]
    popcnt  %rax, %rax              # rax = popcount(a[i])

    mov     %rax, (%rdx,%r10,8)     # counts[i] = result

    inc     %r10
    jmp     .Lloop

.Ldone:
    vzeroupper
    ret

    .section .rodata
.Lbyte_reverse:
    .byte 7,6,5,4,3,2,1,0, 15,14,13,12,11,10,9,8
    .byte 7,6,5,4,3,2,1,0, 15,14,13,12,11,10,9,8

    .size popcount, .-popcount
