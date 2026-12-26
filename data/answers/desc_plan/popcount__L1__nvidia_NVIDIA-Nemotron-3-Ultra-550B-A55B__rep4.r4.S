.section .rodata
.align 32
nibble_popcnt:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
mask_0x0F:
    .fill 32, 1, 0x0f
ones16:
    .fill 16, 2, 1          /* 16 words of 1 (32 bytes) */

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
    vpsrlw  $4, %ymm1, %ymm1      /* high nibbles -> low 4 bits (per byte) */
    vpand   mask_0x0F(%rip), %ymm0, %ymm0   /* low nibbles */
    vpand   mask_0x0F(%rip), %ymm1, %ymm1   /* high nibbles */
    vpshufb nibble_popcnt(%rip), %ymm0, %ymm0  /* popcount low nibbles */
    vpshufb nibble_popcnt(%rip), %ymm1, %ymm1  /* popcount high nibbles */
    vpaddb  %ymm1, %ymm0, %ymm0   /* byte popcounts (0..8) */

    /* Horizontal sum per 64-bit lane using VPSADBW against zero */
    vxorps  %ymm1, %ymm1, %ymm1   /* zero */
    vpsadbw %ymm1, %ymm0, %ymm0   /* 4 x 16-bit partial sums per 64-bit lane */

    /* Reduce 4 partial sums to a single 32-bit total per lane */
    vpshufd $0x4E, %ymm0, %ymm1   /* swap 32-bit halves within each 64-bit lane */
    vpaddw  %ymm1, %ymm0, %ymm0   /* each 32-bit word = sum of two partials */
    vpmaddwd ones16(%rip), %ymm0, %ymm0  /* pairwise add -> two 32-bit totals per lane */

    /* Extract 4 totals and store */
    vextracti128 $1, %ymm0, %xmm1     /* high 128 bits -> xmm1 (lanes 2,3) */
    /* low 128 bits in xmm0 (lanes 0,1) */
    vpextrd $0, %xmm0, %eax
    mov     %rax, (%rdx)
    vpextrd $2, %xmm0, %eax
    mov     %rax, 8(%rdx)
    vpextrd $0, %xmm1, %eax
    mov     %rax, 16(%rdx)
    vpextrd $2, %xmm1, %eax
    mov     %rax, 24(%rdx)

    add     $32, %rsi                 /* advance a by 4*8 bytes */
    add     $32, %rdx                 /* advance counts by 4*8 bytes */
    dec     %rcx
    jnz     .Lvec_loop

    /* Scalar tail loop: handles remainder (n % 4) elements */
.Ltail_loop:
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
