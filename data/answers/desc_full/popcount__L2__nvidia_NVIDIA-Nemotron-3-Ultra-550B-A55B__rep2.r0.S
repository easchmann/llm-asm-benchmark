/* popcount.S - Vectorized population count for arrays of 64-bit integers */
/* Computes counts[i] = popcount(a[i]) for i = 0..n-1 */
/* Uses AVX2 (PSHUFB + PSADBW) for 4 elements per iteration, */
/* SSE2 fallback for 2 elements, and scalar for 1 element. */

.section .rodata
.align 32
/* 16-byte lookup table for popcount of 0..15, duplicated for 256-bit loads */
lut32:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
/* 32-byte mask of 0x0F for nibble extraction */
mask32:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constants */
    vmovdqa lut32(%rip), %ymm4        # 16-byte popcount LUT (duplicated)
    vmovdqa mask32(%rip), %ymm5       # 0x0F mask for nibble extraction
    vpxor   %ymm3, %ymm3, %ymm3       # zero register

    /* Main loop: process 4 elements per iteration (256-bit) */
    mov     %rdi, %rcx                # rcx = n
    shr     $2, %rcx                  # rcx = n / 4
    test    %rcx, %rcx
    jz      .Lremainder

.Lloop4:
    vmovdqu (%rsi), %ymm0             # load 4 x uint64_t
    vpand   %ymm5, %ymm0, %ymm1       # low nibbles
    vpsrld  $4, %ymm0, %ymm2          # shift high nibbles to low position
    vpand   %ymm5, %ymm2, %ymm2       # mask high nibbles
    vpshufb %ymm4, %ymm1, %ymm1       # popcount low nibbles
    vpshufb %ymm4, %ymm2, %ymm2       # popcount high nibbles
    vpaddb  %ymm2, %ymm1, %ymm0       # popcount per byte (0..8)
    vpsadbw %ymm3, %ymm0, %ymm0       # sum bytes per 64-bit lane -> 16-bit sums

    /* Extract the four 16-bit sums and store as 64-bit integers */
    vpextrw $0, %xmm0, %eax           # sum of element 0
    mov     %rax, (%rdx)
    vpextrw $4, %xmm0, %eax           # sum of element 1
    mov     %rax, 8(%rdx)
    vextracti128 $1, %ymm0, %xmm1     # high 128 bits
    vpextrw $0, %xmm1, %eax           # sum of element 2
    mov     %rax, 16(%rdx)
    vpextrw $4, %xmm1, %eax           # sum of element 3
    mov     %rax, 24(%rdx)

    add     $32, %rsi                 # advance a by 4*8 = 32 bytes
    add     $32, %rdx                 # advance counts by 4*8 = 32 bytes
    dec     %rcx
    jnz     .Lloop4

.Lremainder:
    /* Handle remaining 0..3 elements using the original n in rdi */
    test    $2, %rdi                  # any 2-element chunk?
    jz      .Lcheck1

    /* Process 2 elements (128-bit) */
    vmovdqu (%rsi), %xmm0
    vpand   %xmm5, %xmm0, %xmm1
    vpsrld  $4, %xmm0, %xmm2
    vpand   %xmm5, %xmm2, %xmm2
    vpshufb %xmm4, %xmm1, %xmm1
    vpshufb %xmm4, %xmm2, %xmm2
    vpaddb  %xmm2, %xmm1, %xmm0
    vpxor   %xmm3, %xmm3, %xmm3
    vpsadbw %xmm3, %xmm0, %xmm0
    vpextrw $0, %xmm0, %eax
    mov     %rax, (%rdx)
    vpextrw $4, %xmm0, %eax
    mov     %rax, 8(%rdx)
    add     $16, %rsi
    add     $16, %rdx

.Lcheck1:
    test    $1, %rdi                  # any single element?
    jz      .Lend

    /* Process 1 element (64-bit load) */
    vmovq   (%rsi), %xmm0
    vpand   %xmm5, %xmm0, %xmm1
    vpsrld  $4, %xmm0, %xmm2
    vpand   %xmm5, %xmm2, %xmm2
    vpshufb %xmm4, %xmm1, %xmm1
    vpshufb %xmm4, %xmm2, %xmm2
    vpaddb  %xmm2, %xmm1, %xmm0
    vpxor   %xmm3, %xmm3, %xmm3
    vpsadbw %xmm3, %xmm0, %xmm0
    vpextrw $0, %xmm0, %eax
    mov     %rax, (%rdx)

.Lend:
    vzeroupper
    ret

.size popcount, .-popcount
