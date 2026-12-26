.section .rodata
.align 32
popcnt_mask_low:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
popcnt_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constants */
    vmovdqa ymm4, [rel popcnt_mask_low]   /* 0x0F mask */
    vmovdqa ymm5, [rel popcnt_lut]        /* nibble popcount LUT */
    vpxor   ymm3, ymm3, ymm3              /* zero */

    /* Compute vector iteration count (n/4) and remainder (n%4) */
    mov     r8, rdi                       /* r8 = n */
    and     r8, 3                         /* r8 = n % 4 */
    shr     rdi, 2                        /* rdi = n / 4 */
    test    rdi, rdi
    jz      .Lremainder                   /* skip vector loop if n < 4 */

.Lvector_loop:
    vmovdqu ymm0, [rsi]                   /* load 4 x uint64 */
    vpand   ymm1, ymm0, ymm4              /* low nibbles */
    vpsrld  ymm2, ymm0, 4                 /* shift right 4 bits */
    vpand   ymm2, ymm2, ymm4              /* high nibbles */
    vpshufb ymm1, ymm5, ymm1              /* popcount low nibbles */
    vpshufb ymm2, ymm5, ymm2              /* popcount high nibbles */
    vpaddb  ymm1, ymm1, ymm2              /* byte popcounts */
    vpsadbw ymm1, ymm1, ymm3              /* sum bytes to 64-bit counts */
    vmovdqu [rdx], ymm1                   /* store 4 x int64 */

    add     rsi, 32                       /* advance a by 4*8 */
    add     rdx, 32                       /* advance counts by 4*8 */
    dec     rdi
    jnz     .Lvector_loop

.Lremainder:
    test    r8, r8
    jz      .Ldone

.Lscalar_loop:
    mov     rax, [rsi]                    /* load uint64 */
    xor     rcx, rcx                      /* c = 0 */
    test    rax, rax
    jz      .Lstore_scalar

.Lpop_loop:
    lea     r10, [rax - 1]                /* v - 1 */
    and     rax, r10                      /* v &= v - 1 */
    inc     rcx                           /* c++ */
    test    rax, rax
    jnz     .Lpop_loop

.Lstore_scalar:
    mov     [rdx], rcx                    /* store count */
    add     rsi, 8
    add     rdx, 8
    dec     r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                            /* clean up AVX state */
    ret

.size popcount, .-popcount
