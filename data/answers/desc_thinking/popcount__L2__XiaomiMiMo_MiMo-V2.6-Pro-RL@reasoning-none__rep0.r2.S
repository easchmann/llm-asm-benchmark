    .globl popcount
    .text
    .align 16
popcount:
    # Registers:
    # n       -> %rdi
    # a       -> %rsi
    # counts  -> %rdx

    # Check if we have at least 4 elements
    cmpq $4, %rdi
    jl .Lscalar_only

.Lvector_loop:
    # Load 4 unsigned longs (32 bytes) from a
    vmovdqu (%rsi), %ymm0

    # SWAR popcount: ymm0 = popcount of each 64-bit element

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

    # Step 4: x = x + (x >> 8)
    vpsrlq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    # Step 5: x = x + (x >> 16)
    vpsrlq $16, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    # Step 6: x = x + (x >> 32)
    vpsrlq $32, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    # Store the 4 long counts
    vmovdqu %ymm0, (%rdx)

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi

    cmpq $4, %rdi
    jge .Lvector_loop

.Lscalar_only:
    # Process remaining elements (0 to 3)
    testq %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rax               # Load a[i]

    # Calculate Popcount using SWAR
    movq %rax, %rcx
    shrq $1, %rcx
    movabsq $0x5555555555555555, %r8
    andq %r8, %rcx
    subq %rcx, %rax                 # x = x - ((x >> 1) & 0x5555...)

    movq %rax, %rcx
    shrq $2, %rcx
    movabsq $0x3333333333333333, %r8
    andq %r8, %rcx
    andq %r8, %rax
    addq %rcx, %rax                 # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)

    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    movabsq $0x0F0F0F0F0F0F0F0F, %r8
    andq %r8, %rax                 # x = (x + (x >> 4)) & 0x0F0F...

    movq %rax, %rcx
    shrq $8, %rcx
    addq %rcx, %rax

    movq %rax, %rcx
    shrq $16, %rcx
    addq %rcx, %rax

    shrq $32, %rax

    movq %rax, (%rdx)              # Store counts[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
