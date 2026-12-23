.text
.globl popcount
.type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    movq  %rdi, %r8

    # Vector portion: largest multiple of 4 <= n
    movq  %rdi, %rax
    andq  $-4, %rax
    subq  %rax, %r8          # scalar remainder count
    movq  %rax, %rcx
    shrq  $2, %rcx           # number of 4-element groups

    # Build broadcast constants using vpbroadcastd (AVX2)
    movl  $0x55555555, %eax
    movd  %eax, %xmm0
    vpbroadcastd %xmm0, %ymm1       # 0x5555555555555555

    movl  $0x33333333, %eax
    movd  %eax, %xmm0
    vpbroadcastd %xmm0, %ymm2       # 0x3333333333333333

    movl  $0x0F0F0F0F, %eax
    movd  %eax, %xmm0
    vpbroadcastd %xmm0, %ymm3       # 0x0F0F0F0F0F0F0F0F

    movl  $0x01010101, %eax
    movd  %eax, %xmm0
    vpbroadcastd %xmm0, %ymm4       # 0x0101010101010101

    movl  $0x0000FFFF, %eax
    movd  %eax, %xmm0
    vpbroadcastd %xmm0, %ymm5       # 0x000000000000FFFF

    # Scalar constants
    movabs $0x5555555555555555, %r10
    movabs $0x3333333333333333, %r11
    movabs $0x0F0F0F0F0F0F0F0F, %r9

    .align 4
vec_loop:
    vmovdqu  0(%rsi), %ymm0

    # Step 1: n - ((n >> 1) & 0x5555555555555555)
    vmovdqu   %ymm0, %ymm6
    vpsrlq    $1, %ymm6, %ymm6
    vpand     %ymm1, %ymm6, %ymm6
    vpsubq    %ymm6, %ymm0, %ymm0

    # Step 2: (n & 0x33333333) + ((n >> 2) & 0x33333333)
    vmovdqu   %ymm0, %ymm6
    vpand     %ymm2, %ymm6, %ymm6
    vpsrlq    $2, %ymm0, %ymm0
    vpand     %ymm2, %ymm0, %ymm0
    vpaddq    %ymm6, %ymm0, %ymm0

    # Step 3: (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
    vmovdqu   %ymm0, %ymm6
    vpsrlq    $4, %ymm6, %ymm6
    vpaddq    %ymm6, %ymm0, %ymm0
    vpand     %ymm3, %ymm0, %ymm0

    # Sum 8 bytes per 64-bit lane: pmaddubsw with ones
    vpmaddubsw %ymm4, %ymm0

    # Horizontal reduction: 4 x 16-bit -> 1 per 64-bit lane
    vmovdqu   %ymm0, %ymm6
    vpsrlq    $32, %ymm6, %ymm6
    vpaddw    %ymm6, %ymm0

    vmovdqu   %ymm0, %ymm6
    vpsrlq    $16, %ymm6, %ymm6
    vpaddw    %ymm6, %ymm0

    # Mask to keep only low 16 bits of each 64-bit lane
    vpand     %ymm5, %ymm0, %ymm0

    vmovdqu   %ymm0, 0(%rdx)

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
