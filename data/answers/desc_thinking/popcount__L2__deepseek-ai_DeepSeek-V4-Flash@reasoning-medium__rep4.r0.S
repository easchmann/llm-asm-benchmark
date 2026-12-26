.globl popcount
.text
popcount:
    # rdi = n, rsi = a, rdx = counts
    movq %rdi, %r8          # r8 = n
    movq %rdi, %rcx
    shrq $2, %rcx           # rcx = n/4 (full vector chunks)
    andq $3, %r8            # r8 = n%4 (scalar remainder)

    test %rcx, %rcx
    jz .Lscalar_start

    # Broadcast masks for popcount algorithm
    movq $0x5555555555555555, %rax
    vpbroadcastq %rax, %ymm1
    movq $0x3333333333333333, %rax
    vpbroadcastq %rax, %ymm2
    movq $0x0F0F0F0F0F0F0F0F, %rax
    vpbroadcastq %rax, %ymm3
    movq $0x7F, %rax
    vpbroadcastq %rax, %ymm4

.Lvector_loop:
    vmovdqu (%rsi), %ymm0   # load 4 unsigned longs

    # x = x - ((x >> 1) & 0x5555...)
    vpsrlq $1, %ymm0, %ymm5
    vpand  %ymm5, %ymm1, %ymm5
    vpsubq %ymm5, %ymm0, %ymm0

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq $2, %ymm0, %ymm5
    vpand  %ymm5, %ymm2, %ymm5
    vpand  %ymm0, %ymm2, %ymm0
    vpaddq %ymm5, %ymm0, %ymm0

    # x = (x + (x >> 4)) & 0x0F0F...
    vpsrlq $4, %ymm0, %ymm5
    vpaddq %ymm5, %ymm0, %ymm0
    vpand  %ymm0, %ymm3, %ymm0

    # x = x + (x >> 8) + (x >> 16) + (x >> 32)
    vpsrlq $8,  %ymm0, %ymm5
    vpaddq %ymm5, %ymm0, %ymm0
    vpsrlq $16, %ymm0, %ymm5
    vpaddq %ymm5, %ymm0, %ymm0
    vpsrlq $32, %ymm0, %ymm5
    vpaddq %ymm5, %ymm0, %ymm0
    vpand  %ymm0, %ymm4, %ymm0   # final mask 0x7F

    vmovdqu %ymm0, (%rdx)   # store 4 results
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lvector_loop

.Lscalar_start:
    test %r8, %r8
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rax
    popcnt %rax, %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
