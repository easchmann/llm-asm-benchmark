    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = counts
    testq   %rdi, %rdi
    jle     .done

    # Set up AVX2 popcount constants
    vpbroadcastq    .LC0(%rip), %ymm8   # ymm8 = 0x0101010101010101
    vpbroadcastq    .LC1(%rip), %ymm9   # ymm9 = 0x5555555555555555
    vpbroadcastq    .LC2(%rip), %ymm10  # ymm10 = 0x3333333333333333
    vpbroadcastq    .LC3(%rip), %ymm11  # ymm11 = 0x0F0F0F0F0F0F0F0F

    cmpq    $4, %rdi
    jl      .scalar_loop

.vec_loop:
    vmovdqu (%rsi), %ymm0               # load 4 unsigned longs
    addq    $32, %rsi

    # Stage 1: ymm1 = (v & 0x55555555) + ((v >> 1) & 0x55555555)
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm9, %ymm1, %ymm1
    vpand   %ymm9, %ymm0, %ymm2
    vpaddb  %ymm1, %ymm2, %ymm1

    # Stage 2: ymm2 = (y & 0x33333333) + ((y >> 2) & 0x33333333)
    vpsrlq  $2, %ymm1, %ymm2
    vpand   %ymm10, %ymm2, %ymm2
    vpand   %ymm10, %ymm1, %ymm1
    vpaddb  %ymm1, %ymm2, %ymm2

    # Stage 3: ymm1 = (z & 0x0F0F0F0F) + ((z >> 4) & 0x0F0F0F0F)
    vpsrlq  $4, %ymm2, %ymm1
    vpand   %ymm11, %ymm1, %ymm1
    vpand   %ymm11, %ymm2, %ymm2
    vpaddb  %ymm1, %ymm2, %ymm1

    # Multiply by 0x0101010101010101 to sum the bytes
    vpmullq %ymm8, %ymm1, %ymm1

    # Extract high 64 bits of each 128-bit lane (the counts)
    vpsrlq  $56, %ymm1, %ymm1

    # Store 4 qwords of signed long
    vmovdqu %ymm1, (%rdx)
    addq    $32, %rdx

    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .vec_loop

    testq   %rdi, %rdi
    jle     .done

.scalar_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi

    movq    %rax, %rcx
    shrq    $1, %rcx
    movabsq $0x5555555555555555, %r8
    andq    %r8, %rcx
    andq    %r8, %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    movabsq $0x3333333333333333, %r8
    andq    %r8, %rcx
    andq    %r8, %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    movabsq $0x0F0F0F0F0F0F0F0F, %r8
    andq    %r8, %rcx
    andq    %r8, %rax
    addq    %rcx, %rax

    movabsq $0x0101010101010101, %r8
    imulq   %r8
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rdx

    decq    %rdi
    jnz     .scalar_loop

.done:
    vzeroupper
    ret

    .size   popcount, .-popcount

    .section .rodata
    .align 32
.LC0:
    .quad   0x0101010101010101
    .quad   0x0101010101010101
    .quad   0x0101010101010101
    .quad   0x0101010101010101
.LC1:
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
.LC2:
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
.LC3:
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
