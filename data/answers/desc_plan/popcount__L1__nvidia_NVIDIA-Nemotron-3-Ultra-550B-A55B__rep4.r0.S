.section .rodata
.align 32
nibble_popcnt:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
mask_0x0F:
    .fill 32, 1, 0x0f

.section .text
.align 16
.globl popcount
.type popcount, @function
popcount:
    /* Arguments:
     *   RDI = n (long)
     *   RSI = a (const unsigned long*)
     *   RDX = counts (long*)
     */
    mov     %rdi, %rcx            /* rcx = n */
    shr     $2, %rcx              /* rcx = n / 4 (vector loop iterations) */
    test    %rcx, %rcx
    jz      .Ltail_loop           /* if n < 4, skip vector loop */

    /* Vector main loop: processes 4 uint64_t per iteration */
.Lvec_loop:
    vmovdqu (%rsi), %ymm0         /* load 4 x uint64_t (32 bytes) */

    /* Compute popcount per byte using nibble lookup */
    vmovdqa %ymm0, %ymm1          /* copy for high nibbles */
    vpsrlw  $4, %ymm1, %ymm1      /* high nibbles -> low 4 bits */
    vpand   mask_0x0F(%rip), %ymm0, %ymm0  /* low nibbles */
    vpand   mask_0x0F(%rip), %ymm1, %ymm1  /* high nibbles */
    vpshufb nibble_popcnt(%rip), %ymm0, %ymm0  /* popcount low nibbles */
    vpshufb nibble_popcnt(%rip), %ymm1, %ymm1  /* popcount high nibbles */
    vpaddb  %ymm1, %ymm0, %ymm0   /* byte popcounts (0..8) */

    /* Horizontal sum per 64-bit lane using VPSADBW against zero */
    vxorps  %ymm1, %ymm1, %ymm1   /* zero */
    vpsadbw %ymm1, %ymm0, %ymm0   /* 4 x 16-bit popcounts in low 16 bits of each 64-bit lane */

    /* Extract 4 x 64-bit results and store */
    vextracti128 $1, %ymm0, %xmm1     /* high 128 bits -> xmm1 (lanes 2,3) */
    vpextrw  $0, %xmm0, %r8w          /* lane 0 */
    vpextrw  $4, %xmm0, %r9w          /* lane 1 */
    vpextrw  $0, %xmm1, %r10w         /* lane 2 */
    vpextrw  $4, %xmm1, %r11w         /* lane 3 */

    mov     %r8, (%rdx)
    mov     %r9, 8(%rdx)
    mov     %r10, 16(%rdx)
    mov     %r11, 24(%rdx)

    add     $32, %rsi                 /* advance a by 4*8 bytes */
    add     $32, %rdx                 /* advance counts by 4*8 bytes */
    dec     %rcx
    jnz     .Lvec_loop

    /* Scalar tail loop: handles remainder (n % 4) elements */
.Ltail_loop:
    /* Compute remainder: original n in rdi, vector iterations done = (original n / 4) * 4 */
    /* We can recompute: remainder = n & 3 */
    mov     %rdi, %rcx
    and     $3, %rcx                  /* rcx = n % 4 */
    jz      .Ldone

.Lscalar_loop:
    popcnt  (%rsi), %rax              /* load 64-bit from a[i] and popcnt */
    mov     %rax, (%rdx)              /* store to counts[i] */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret
.size popcount, .-popcount
