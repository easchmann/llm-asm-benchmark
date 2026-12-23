    .text
    .globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    movq %rdi, %r8               # r8 = n
    movq %rdi, %rcx
    andq $-4, %rcx               # rcx = n & ~3 (number of elements in groups of 4)
    movq %rdi, %r9
    andq $3, %r9                 # r9 = n % 4 (remaining elements)

    testq %rcx, %rcx
    jz .Lscalar_loop

    # Process 4 elements at a time using AVX2 SWAR popcount
.Lvector_loop:
    vmovdqu (%rsi), %ymm0        # load 4 unsigned long values

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlq $1, %ymm0, %ymm1
    vpand mask_5555(%rip), %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlq $2, %ymm0, %ymm1
    vpand mask_3333(%rip), %ymm1, %ymm1
    vpand mask_3333(%rip), %ymm0, %ymm2
    vpaddq %ymm1, %ymm2, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand mask_0f0f(%rip), %ymm0, %ymm0

    # Sum bytes across each 64‑bit lane
    # x = (x + (x >> 8)) & 0x00FF00FF00FF00FF
    vpsrlq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand mask_00ff00ff(%rip), %ymm0, %ymm0

    # x = (x + (x >> 16)) & 0x0000FFFF0000FFFF
    vpsrlq $16, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand mask_0000ffff(%rip), %ymm0, %ymm0

    # x = (x + (x >> 32)) & 0x00000000FFFFFFFF
    vpsrlq $32, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand mask_00000000ffffffff(%rip), %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)        # store four results
    addq $32, %rsi               # advance pointers
    addq $32, %rdx
    subq $4, %rcx
    jnz .Lvector_loop

.Lscalar_loop:
    testq %r9, %r9
    jz .Ldone

    # Process remaining elements one at a time (scalar SWAR)
.Lscalar_loop_body:
    movq (%rsi), %rax
    # Step 1
    movq %rax, %r11
    shrq $1, %r11
    movabs $0x5555555555555555, %r10
    andq %r10, %r11
    subq %r11, %rax
    # Step 2
    movq %rax, %r11
    shrq $2, %r11
    movabs $0x3333333333333333, %r10
    andq %r10, %r11
    andq %r10, %rax
    addq %r11, %rax
    # Step 3
    movq %rax, %r11
    shrq $4, %r11
    addq %r11, %rax
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    andq %r10, %rax
    # Step 4
    movq %rax, %r11
    shrq $8, %r11
    addq %r11, %rax
    movabs $0x00FF00FF00FF00FF, %r10
    andq %r10, %rax
    movq %rax, %r11
    shrq $16, %r11
    addq %r11, %rax
    movabs $0x0000FFFF0000FFFF, %r10
    andq %r10, %rax
    movq %rax, %r11
    shrq $32, %r11
    addq %r11, %rax
    movabs $0x00000000FFFFFFFF, %r10
    andq %r10, %rax
    # result in rax
    movq %rax, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jnz .Lscalar_loop_body

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
mask_5555:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
mask_3333:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
mask_0f0f:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
mask_00ff00ff:
    .quad 0x00FF00FF00FF00FF, 0x00FF00FF00FF00FF, 0x00FF00FF00FF00FF, 0x00FF00FF00FF00FF
mask_0000ffff:
    .quad 0x0000FFFF0000FFFF, 0x0000FFFF0000FFFF, 0x0000FFFF0000FFFF, 0x0000FFFF0000FFFF
mask_00000000ffffffff:
    .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF, 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
