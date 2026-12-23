    .globl popcount
    .text
    .align 16
popcount:
    # Registers:
    # n       -> %rdi
    # a       -> %rsi
    # counts  -> %rdx

    # Check if we have at least 8 elements
    cmpq $8, %rdi
    jl .Lscalar_only

.Lvector_loop:
    # Load 8 unsigned longs (64 bytes)
    vmovdqu (%rsi), %ymm0           # ymm0 = a[i..i+7]

    # Process x - ((x >> 1) & 0x5555...)
    vpsrlq $1, %ymm0, %ymm1         # ymm1 = x >> 1
    movabs $0x5555555555555555, %rax
    vmovq %rax, %xmm2
    vpbroadcastq %ymm2, %ymm2       # ymm2 = 0x5555...
    vpand %ymm2, %ymm1, %ymm1       # ymm1 = (x >> 1) & 0x5555...
    vpsubq %ymm1, %ymm0, %ymm0      # ymm0 = x - ((x >> 1) & 0x5555...)

    # Process (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movabs $0x3333333333333333, %rax
    vmovq %rax, %xmm2
    vpbroadcastq %ymm2, %ymm2       # ymm2 = 0x3333...
    vpsrlq $2, %ymm0, %ymm1         # ymm1 = x >> 2
    vpand %ymm2, %ymm1, %ymm1       # ymm1 = (x >> 2) & 0x3333...
    vpand %ymm2, %ymm0, %ymm0       # ymm0 = x & 0x3333...
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = (x & 0x3333...) + ((x >> 2) & 0x3333...)

    # Process (x + (x >> 4)) & 0x0F0F...
    vpsrlq $4, %ymm0, %ymm1         # ymm1 = x >> 4
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = x + (x >> 4)
    movabs $0x0F0F0F0F0F0F0F0F, %rax
    vmovq %rax, %xmm2
    vpbroadcastq %ymm2, %ymm2       # ymm2 = 0x0F0F...
    vpand %ymm2, %ymm0, %ymm0       # ymm0 = (x + (x >> 4)) & 0x0F0F...

    # Process x + (x >> 8)
    vpsrlq $8, %ymm0, %ymm1         # ymm1 = x >> 8
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = x + (x >> 8)

    # Process x + (x >> 16)
    vpsrlq $16, %ymm0, %ymm1        # ymm1 = x >> 16
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = x + (x >> 16)

    # Process x + (x >> 32)
    vpsrlq $32, %ymm0, %ymm1        # ymm1 = x >> 32
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = x + (x >> 32)

    # Store the 8 long counts
    vmovdqu %ymm0, (%rdx)

    # Advance pointers
    addq $64, %rsi
    addq $64, %rdx
    subq $8, %rdi

    cmpq $8, %rdi
    jge .Lvector_loop

.Lscalar_only:
    # Process remaining elements (0 to 7)
    testq %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rax               # Load a[i]

    # Calculate Popcount using SWAR
    movq %rax, %rcx
    shrq $1, %rcx
    movabs $0x5555555555555555, %r8
    andq %r8, %rcx
    subq %rcx, %rax                 # x = x - ((x >> 1) & 0x5555...)

    movq %rax, %rcx
    shrq $2, %rcx
    movabs $0x3333333333333333, %r8
    andq %r8, %rcx
    andq %r8, %rax
    addq %rcx, %rax                 # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)

    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    movabs $0x0F0F0F0F0F0F0F0F, %r8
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
