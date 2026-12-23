.section .rodata
.align 32
mask_0f:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

popcnt_lut_32:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
.globl popcount
.type popcount, @function
popcount:
    /* System V ABI: RDI=n, RSI=a, RDX=counts */
    mov     %rdi, %rcx          /* n */
    mov     %rsi, %r8           /* running pointer for a */
    mov     %rdx, %r9           /* running pointer for counts */

    /* Vector loop count = n / 4, remainder = n % 4 */
    mov     %rcx, %r10
    shr     $2, %rcx            /* RCX = n/4 (vector loop counter) */
    and     $3, %r10            /* R10 = n%4 (remainder) */

    /* Save remainder on stack */
    push    %r10

    /* Load constants */
    vmovdqu mask_0f(%rip), %ymm0
    vmovdqu popcnt_lut_32(%rip), %ymm1
    vpxor   %ymm2, %ymm2, %ymm2     /* zero */

    test    %rcx, %rcx
    jz      .Lscalar

.Lvector:
    /* Load 4 elements (32 bytes) */
    vmovdqu (%r8), %ymm3

    /* Low nibbles: v & 0x0F */
    vpand   %ymm0, %ymm3, %ymm4

    /* High nibbles: (v >> 4) & 0x0F */
    vpsrlq  $4, %ymm3, %ymm5
    vpand   %ymm0, %ymm5, %ymm5

    /* Popcount via 4-bit LUT (VPSHUFB operates per 128-bit lane) */
    /* Correct operand order: vpshufb mask, data, dest */
    vpshufb %ymm1, %ymm4, %ymm6     /* popcount low nibble */
    vpshufb %ymm1, %ymm5, %ymm7     /* popcount high nibble */

    /* Sum low + high nibble popcounts per byte */
    vpaddb  %ymm7, %ymm6, %ymm3     /* byte popcounts (0..8) */

    /* Horizontal sum of 8 bytes per 64-bit lane -> 16-bit result in low 16 bits of each lane */
    vpsadbw %ymm2, %ymm3, %ymm4     /* %ymm4 now holds four 64-bit lanes with counts */

    /* Extract four 64-bit counts and store */
    vextracti128 $0, %ymm4, %xmm0   /* lanes 0,1 */
    vmovq   %xmm0, %rax             /* element 0 */
    vpextrq $1, %xmm0, %rdx         /* element 1 */
    vextracti128 $1, %ymm4, %xmm1   /* lanes 2,3 */
    vmovq   %xmm1, %r10             /* element 2 */
    vpextrq $1, %xmm1, %r11         /* element 3 */

    mov     %rax, (%r9)
    mov     %rdx, 8(%r9)
    mov     %r10, 16(%r9)
    mov     %r11, 24(%r9)

    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lvector

.Lscalar:
    /* Restore remainder into RCX */
    pop     %rcx
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    mov     (%r8), %rax             /* load value */
    xor     %r10, %r10              /* popcount accumulator */

.Lpopcnt_loop:
    test    %rax, %rax
    jz      .Lpopcnt_done
    lea     1(%r10), %r10           /* c++ */
    lea     -1(%rax), %r11          /* v-1 */
    and     %r11, %rax              /* v &= v-1 */
    jmp     .Lpopcnt_loop

.Lpopcnt_done:
    mov     %r10, (%r9)             /* store count */
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size popcount, .-popcount
