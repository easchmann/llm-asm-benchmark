.text
.align 16
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    testq   %rdi, %rdi
    jle     .Ldone

    # Vector constants (AVX2)
    vpcmpeqb %ymm0, %ymm0, %ymm0          # ymm0 = all-ones
    vpsrlq   $4, %ymm0, %ymm1             # ymm1 = 0x0F0F0F0F0F0F0F0F... (low nibble mask)
    vmovdqa  %ymm1, %ymm12                # keep mask in ymm12
    vpxor    %ymm13, %ymm13, %ymm13       # ymm13 = zero
    vmovdqa  .Lcnt4(%rip), %ymm14         # ymm14 = 4-bit popcount LUT (repeated 4x)

    xorl    %ecx, %ecx                    # i = 0 (element index)

.Lvec_loop:
    cmpq    $4, %rdi
    jl      .Ltail

    # Load 4 x uint64 (256 bits)
    vmovdqu (%rsi,%rcx,8), %ymm0
    vmovdqa %ymm0, %ymm1

    # Low nibbles
    vpand   %ymm12, %ymm0, %ymm0          # ymm0 &= 0x0F
    vpshufb %ymm14, %ymm0, %ymm0          # ymm0 = LUT[ymm0] (popcount per byte low nibble)

    # High nibbles
    vpsrlq  $4, %ymm1, %ymm1              # ymm1 >>= 4
    vpand   %ymm12, %ymm1, %ymm1          # ymm1 &= 0x0F
    vpshufb %ymm14, %ymm1, %ymm1          # ymm1 = LUT[ymm1] (popcount per byte high nibble)

    vpaddb  %ymm1, %ymm0, %ymm0           # ymm0 = byte popcounts (0..8)

    # Horizontal reduction to 64-bit lanes
    vpsadbw %ymm13, %ymm0, %ymm0          # ymm0: 2x 64-bit sums per 128-bit lane (4 sums total)
    vpermq  $0xEE, %ymm0, %ymm1           # swap 64-bit halves in each 128-bit lane
    vpaddq  %ymm1, %ymm0, %ymm0           # ymm0: 4x 64-bit popcounts

    # Store 4 x long
    vmovdqu %ymm0, (%rdx,%rcx,8)

    addq    $4, %rcx
    subq    $4, %rdi
    jg      .Lvec_loop

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

    # Scalar tail using hardware popcnt
.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.align 16
.Lcnt4:
    # 4-bit popcount LUT, repeated 4 times for 256-bit (32 bytes)
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.size popcount, .-popcount
