    .globl popcount
    .text
    .align 16
popcount:
    cmpq $4, %rdi
    jl .Lscalar_only

.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlq $1, %ymm0, %ymm1
    movabsq $0x5555555555555555, %rax
    vmovq %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpand %ymm2, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlq $2, %ymm0, %ymm1
    movabsq $0x3333333333333333, %rax
    vmovq %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpand %ymm2, %ymm1, %ymm1
    vpand %ymm2, %ymm0, %ymm0
    vpaddq %ymm1, %ymm0, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    movabsq $0x0F0F0F0F0F0F0F0F, %rax
    vmovq %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpand %ymm2, %ymm0, %ymm0

    # Steps 4-6: horizontal byte sums
    vpsrlq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrlq $16, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrlq $32, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvector_loop

.Lscalar_only:
    testq %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rcx               # rcx = a[i]

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq %rcx, %r8
    shrq $1, %r8
    movabsq $0x5555555555555555, %r9
    andq %r9, %r8
    subq %r8, %rcx

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq %rcx, %r8
    shrq $2, %r8
    movabsq $0x3333333333333333, %r9
    andq %r9, %r8
    andq %r9, %rcx
    addq %r8, %rcx

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq %rcx, %r8
    shrq $4, %r8
    addq %r8, %rcx
    movabsq $0x0F0F0F0F0F0F0F0F, %r9
    andq %r9, %rcx

    # Steps 4-6
    movq %rcx, %r8
    shrq $8, %r8
    addq %r8, %rcx

    movq %rcx, %r8
    shrq $16, %r8
    addq %r8, %rcx

    movq %rcx, %r8
    shrq $32, %r8
    addq %r8, %rcx

    movq %rcx, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
