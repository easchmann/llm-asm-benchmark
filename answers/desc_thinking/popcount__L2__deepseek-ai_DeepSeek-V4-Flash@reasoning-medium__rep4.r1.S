.globl popcount
.text
popcount:
    # rdi = n, rsi = a, rdx = counts
    movq %rdi, %r8          # r8 = n % 2
    movq %rdi, %rcx
    shrq $1, %rcx           # rcx = n / 2 (full 128-bit chunks)
    andq $1, %r8

    test %rcx, %rcx
    jz .Lscalar_start

    # Masks for the 64-bit popcount algorithm
    movq $0x5555555555555555, %rax
    movq %rax, %xmm1
    punpcklqdq %xmm1, %xmm1

    movq $0x3333333333333333, %rax
    movq %rax, %xmm2
    punpcklqdq %xmm2, %xmm2

    movq $0x0F0F0F0F0F0F0F0F, %rax
    movq %rax, %xmm3
    punpcklqdq %xmm3, %xmm3

    movq $0x7F, %rax
    movq %rax, %xmm4
    punpcklqdq %xmm4, %xmm4

.Lvector_loop:
    movdqu (%rsi), %xmm0    # load 2 unsigned longs

    # x = x - ((x >> 1) & 0x5555555555555555)
    movdqa %xmm0, %xmm5
    psrlq $1, %xmm5
    pand %xmm1, %xmm5
    psubq %xmm5, %xmm0

    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movdqa %xmm0, %xmm5
    psrlq $2, %xmm5
    pand %xmm2, %xmm5
    pand %xmm2, %xmm0
    paddq %xmm5, %xmm0

    # x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movdqa %xmm0, %xmm5
    psrlq $4, %xmm5
    paddq %xmm5, %xmm0
    pand %xmm3, %xmm0

    # x = x + (x >> 8) + (x >> 16) + (x >> 32)
    movdqa %xmm0, %xmm5
    psrlq $8, %xmm5
    paddq %xmm5, %xmm0
    movdqa %xmm0, %xmm5
    psrlq $16, %xmm5
    paddq %xmm5, %xmm0
    movdqa %xmm0, %xmm5
    psrlq $32, %xmm5
    paddq %xmm5, %xmm0

    pand %xmm4, %xmm0       # final mask: popcount fits in 7 bits

    movdqu %xmm0, (%rdx)    # store 2 results

    addq $16, %rsi
    addq $16, %rdx
    decq %rcx
    jnz .Lvector_loop

.Lscalar_start:
    test %r8, %r8
    jz .Ldone

    movq (%rsi), %rax
    popcnt %rax, %rax
    movq %rax, (%rdx)

.Ldone:
    ret
