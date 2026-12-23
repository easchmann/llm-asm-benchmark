.section .rodata
.align 32
nibble_popcount_table:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
mask_low_nibble:
    .fill 32, 1, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # Arguments:
    #   %rdi = n (long)
    #   %rsi = a (const unsigned long*)
    #   %rdx = counts (long*)

    # Compute main loop count (n / 4) and remainder (n % 4)
    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (main loop iterations)
    mov     %rdi, %r8
    and     $3, %r8               # r8  = n % 4 (remainder)

    # Load constants into vector registers
    vmovdqu mask_low_nibble(%rip), %ymm6       # ymm6 = 0x0F (low nibble mask)
    vmovdqu nibble_popcount_table(%rip), %ymm7 # ymm7 = 16-byte popcount LUT repeated twice
    vpsllw  $4, %ymm6, %ymm5                   # ymm5 = 0xF0 (high nibble mask)
    vpxor   %ymm8, %ymm8, %ymm8                # ymm8 = 0 (zero vector for PSADBW)

    test    %rcx, %rcx
    jz      .Ltail

.Lmain_loop:
    # Load 4 x unsigned long (32 bytes)
    vmovdqu (%rsi), %ymm0

    # --- Low nibble popcount ---
    vpand   %ymm6, %ymm0, %ymm1                # ymm1 = ymm0 & 0x0F
    vpshufb %ymm1, %ymm7, %ymm1                # ymm1 = LUT[ymm1] (popcount low nibble)

    # --- High nibble popcount ---
    vpand   %ymm5, %ymm0, %ymm2                # ymm2 = ymm0 & 0xF0
    vpsrlw  $4, %ymm2, %ymm2                   # ymm2 >>= 4 (move high nibble to low)
    vpshufb %ymm2, %ymm7, %ymm2                # ymm2 = LUT[ymm2] (popcount high nibble)

    # Sum low + high nibble popcounts -> byte popcounts (0..8)
    vpaddb  %ymm2, %ymm1, %ymm1

    # Horizontal sum of 8 bytes per 64-bit word -> 16-bit sums at 64-bit lanes
    vpsadbw %ymm8, %ymm1, %ymm1                # ymm1 = PSADBW(ymm1, 0)

    # Extract four 64-bit results and store
    vextracti128 $0, %ymm1, %xmm2              # xmm2 = low 128 bits (elements 0,1)
    vmovq   %xmm2, %rax
    mov     %rax, (%rdx)                       # counts[0]
    vpextrq $1, %xmm2, %rax
    mov     %rax, 8(%rdx)                      # counts[1]

    vextracti128 $1, %ymm1, %xmm3              # xmm3 = high 128 bits (elements 2,3)
    vmovq   %xmm3, %rax
    mov     %rax, 16(%rdx)                     # counts[2]
    vpextrq $1, %xmm3, %rax
    mov     %rax, 24(%rdx)                     # counts[3]

    # Advance pointers and loop
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lmain_loop

.Ltail:
    test    %r8, %r8
    jz      .Ldone

    cmp     $2, %r8
    jb      .Lone_elem                         # remainder 1

    # --- Process 2 elements (128-bit / SSE path) ---
    vmovdqu (%rsi), %xmm0

    vpand   %xmm6, %xmm0, %xmm1
    vpshufb %xmm1, %xmm7, %xmm1

    vpand   %xmm5, %xmm0, %xmm2
    vpsrlw  $4, %xmm2, %xmm2
    vpshufb %xmm2, %xmm7, %xmm2

    vpaddb  %xmm2, %xmm1, %xmm1
    vpsadbw %xmm8, %xmm1, %xmm1

    vmovq   %xmm1, %rax
    mov     %rax, (%rdx)                       # counts[i]
    vpextrq $1, %xmm1, %rax
    mov     %rax, 8(%rdx)                      # counts[i+1]

    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %r8

    cmp     $1, %r8
    jne     .Ldone

.Lone_elem:
    # --- Process 1 element (64-bit load, zero-extended to 128-bit) ---
    vmovq   (%rsi), %xmm0

    vpand   %xmm6, %xmm0, %xmm1
    vpshufb %xmm1, %xmm7, %xmm1

    vpand   %xmm5, %xmm0, %xmm2
    vpsrlw  $4, %xmm2, %xmm2
    vpshufb %xmm2, %xmm7, %xmm2

    vpaddb  %xmm2, %xmm1, %xmm1
    vpsadbw %xmm8, %xmm1, %xmm1

    vmovq   %xmm1, %rax
    mov     %rax, (%rdx)

.Ldone:
    ret

.size popcount, .-popcount
