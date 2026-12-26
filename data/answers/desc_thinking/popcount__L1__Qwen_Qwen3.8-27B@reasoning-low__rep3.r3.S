.text
.globl popcount
.type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    # All ymm registers and rax,rcx,rdx,rsi,rdi,r8-r11 are caller-saved

    # Save n in r8
    movq  %rdi, %r8

    # Compute vector portion (largest multiple of 4 <= n)
    movq  %rdi, %rax
    shrq  $2, %rax
    shlq  $2, %rax

    # Scalar remainder count
    subq  %rax, %r8

    # Vector loop counter (number of 4-element groups)
    movq  %rax, %rcx
    shrq  $2, %rcx

    # Build broadcast constants in YMM registers
    # ymm1 = 0x5555555555555555 replicated
    movd   $0x55555555, %xmm0
    vpshufd $0, %xmm0, %xmm0
    vinserti128 $1, %xmm0, %xmm0, %ymm1

    # ymm2 = 0x3333333333333333 replicated
    movd   $0x33333333, %xmm0
    vpshufd $0, %xmm0, %xmm0
    vinserti128 $1, %xmm0, %xmm0, %ymm2

    # ymm3 = 0x0F0F0F0F0F0F0F0F replicated
    movd   $0x0F0F0F0F, %xmm0
    vpshufd $0, %xmm0, %xmm0
    vinserti128 $1, %xmm0, %xmm0, %ymm3

    # ymm4 = 0x0101010101010101 replicated
    movd   $0x01010101, %xmm0
    vpshufd $0, %xmm0, %xmm0
    vinserti128 $1, %xmm0, %xmm0, %ymm4

    # ymm5 = 0x000000000000FFFF replicated
    movd   $0x0000FFFF, %xmm0
    vpshufd $0, %xmm0, %xmm0
    vinserti128 $1, %xmm0, %xmm0, %ymm5

    # Scalar constants
    movabs $0x5555555555555555, %r10
    movabs $0x3333333333333333, %r11
    movabs $0x0F0F0F0F0F0F0F0F, %r9

    .align 4
vec_loop:
    vmovdqu  (%rsi), %ymm0

    # Step 1: n - ((n >> 1) & 0x5555555555555555)
    vmovdqu  %ymm0, %ymm6
    vpsrlq   $1, %ymm6, %ymm6
    vpand    %ymm1, %ymm6, %ymm6
    vpsubq   %ymm6, %ymm0, %ymm0

    # Step 2: (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333)
    vmovdqu  %ymm0, %ymm6
    vpand    %ymm2, %ymm6, %ymm6
    vpsrlq   $2, %ymm0, %ymm0
    vpand    %ymm2, %ymm0, %ymm0
    vpaddq   %ymm6, %ymm0, %ymm0

    # Step 3: (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
    vmovdqu  %ymm0, %ymm6
    vpsrlq   $4, %ymm6, %ymm6
    vpaddq   %ymm6, %ymm0, %ymm0
    vpand    %ymm3, %ymm0, %ymm0

    # Sum 8 bytes per 64-bit lane via pmaddubsw with 1s
    vpmaddubsw %ymm4, %ymm0, %ymm6

    # Horizontal reduction: 4 x 16-bit -> 1 per 64-bit lane
    vmovdqu  %ymm6, %ymm7
    vpsrlq   $32, %ymm7, %ymm7
    vpaddw   %ymm7, %ymm6, %ymm6

    vmovdqu  %ymm6, %ymm7
    vpsrlq   $16, %ymm7, %ymm7
    vpaddw   %ymm7, %ymm6, %ymm6

    # Mask to keep only low 16 bits of each 64-bit lane
    vpand    %ymm5, %ymm6, %ymm6

    vmovdqu  %ymm6, (%rdx)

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
