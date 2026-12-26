.section .rodata
.align 32
mask1:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
mask2:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
mask4:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
maskFF:
    .quad 0x00000000000000FF, 0x00000000000000FF, 0x00000000000000FF, 0x00000000000000FF

.section .text
.globl popcount
.type popcount, @function
popcount:
    /* RDI = n, RSI = a, RDX = counts */
    mov     %rdi, %rcx          /* rcx = n */
    shr     $2, %rcx            /* rcx = n / 4 (vector loop count) */
    and     $3, %rdi            /* rdi = n % 4 (remainder count) */
    mov     %rdi, %r8           /* r8 = remainder count */

    /* Load constants into YMM3-YMM6 */
    vmovdqa mask1(%rip),  %ymm3
    vmovdqa mask2(%rip),  %ymm4
    vmovdqa mask4(%rip),  %ymm5
    vmovdqa maskFF(%rip), %ymm6

    test    %rcx, %rcx
    jz      .Lremainder_loop

.Lvector_loop:
    /* Load 4 x uint64_t (unaligned) */
    vmovdqu (%rsi), %ymm0

    /* SWAR popcount per 64-bit lane */
    vmovdqa %ymm0, %ymm1
    vpsrlq  $1, %ymm1, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpand   %ymm3, %ymm0, %ymm0
    vpsubq  %ymm1, %ymm0, %ymm0

    vmovdqa %ymm0, %ymm1
    vpsrlq  $2, %ymm1, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpand   %ymm4, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0

    vmovdqa %ymm0, %ymm1
    vpsrlq  $4, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm5, %ymm0, %ymm0

    vmovdqa %ymm0, %ymm1
    vpsrlq  $8,  %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqa %ymm0, %ymm1
    vpsrlq  $16, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqa %ymm0, %ymm1
    vpsrlq  $32, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vpand   %ymm6, %ymm0, %ymm0

    /* Store 4 x long (unaligned) */
    vmovdqu %ymm0, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder_loop:
    test    %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %r9         /* load value */
    xor     %r10, %r10          /* count = 0 */
    test    %r9, %r9
    jz      .Lstore_count

.Lpopcnt_loop:
    lea     -1(%r9), %r11       /* v - 1 */
    and     %r11, %r9           /* v &= v - 1 */
    inc     %r10                /* count++ */
    test    %r9, %r9
    jnz     .Lpopcnt_loop

.Lstore_count:
    mov     %r10, (%rdx)        /* store count */
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size popcount, .-popcount
