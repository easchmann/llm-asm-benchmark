    .section .rodata
    .align 32
m55:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
m33:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
m0f:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
ones:
    .quad 0x0101010101010101, 0x0101010101010101, 0x0101010101010101, 0x0101010101010101
mask16:
    .quad 0x000000000000FFFF, 0x000000000000FFFF, 0x000000000000FFFF, 0x000000000000FFFF

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    # Caller-saved scratch: rax, rcx, r9, r10, r11, ymm0-2

    # Compute vector portion (largest multiple of 4 <= n)
    movq  %rdi, %rax
    shrq  $2, %rax
    shlq  $2, %rax

    # Scalar remainder count
    movq  %rdi, %r8
    subq  %rax, %r8

    # Vector loop counter (number of 4-element groups)
    movq  %rax, %rcx
    shrq  $2, %rcx

    # Load scalar constants into caller-saved registers
    movabs  $0x5555555555555555, %r10
    movabs  $0x3333333333333333, %r11
    movabs  $0x0F0F0F0F0F0F0F0F, %r9

    .align 4
vec_loop:
    vmovdqu  (%rsi), %ymm0

    # Step 1: n - ((n >> 1) & 0x5555555555555555)
    vmovdqu  %ymm0, %ymm1
    vpsrlq   $1, %ymm1, %ymm1
    vpand    m55(%rip), %ymm1, %ymm1
    vpsubq   %ymm1, %ymm0, %ymm0

    # Step 2: (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333)
    vmovdqu  %ymm0, %ymm1
    vpand    m33(%rip), %ymm1, %ymm1
    vpsrlq   $2, %ymm0, %ymm0
    vpand    m33(%rip), %ymm0, %ymm0
    vpaddq   %ymm1, %ymm0, %ymm0

    # Step 3: (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
    vmovdqu  %ymm0, %ymm1
    vpsrlq   $4, %ymm1, %ymm1
    vpaddq   %ymm1, %ymm0, %ymm0
    vpand    m0f(%rip), %ymm0, %ymm0

    # Sum 8 bytes per 64-bit lane -> 4 x 16-bit via pmaddubsw with 1s
    vpmaddubsw ones(%rip), %ymm0, %ymm1

    # Horizontal reduction: 4 x 16-bit -> 1 per 64-bit lane
    vmovdqu  %ymm1, %ymm2
    vpsrlq   $32, %ymm2, %ymm2
    vpaddw   %ymm2, %ymm1, %ymm1

    vmovdqu  %ymm1, %ymm2
    vpsrlq   $16, %ymm2, %ymm2
    vpaddw   %ymm2, %ymm1, %ymm1

    # Mask to keep only low 16 bits of each 64-bit lane
    vpand    mask16(%rip), %ymm1, %ymm1

    vmovdqu  %ymm1, (%rdx)

    addq  $32, %rsi
    addq  $32, %rdx
    decq  %rcx
    jnz   vec_loop

    # Scalar remainder loop
    .align 4
scalar_loop:
    movq  (%rsi), %rax

    # SWAR popcount on rax
    movq  %rax, %rcx
    shrq  $1, %rcx
    andq  %r10, %rcx
    subq  %rcx, %rax

    movq  %rax, %rcx
    andq  %r11, %rcx
    shrq  $2, %rax
    andq  %r11, %rax
    addq  %rcx, %rax

    movq  %rax, %rcx
    shrq  $4, %rcx
    addq  %rcx, %rax
    andq  %r9, %rax

    # Horizontal sum of 8 nibbles into low byte
    movq  %rax, %rcx
    shrq  $32, %rcx
    addq  %rcx, %rax
    movq  %rax, %rcx
    shrq  $16, %rcx
    addq  %rcx, %rax
    movq  %rax, %rcx
    shrq  $8, %rcx
    addq  %rcx, %rax
    andq  $0xFF, %rax

    movq  %rax, (%rdx)
    addq  $8, %rsi
    addq  $8, %rdx
    decq  %r8
    jnz   scalar_loop

    vzeroupper
    ret

    .size popcount, .-popcount
