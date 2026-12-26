/* call-id: 027142
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * AVX2 nibble-LUT (vpshufb) + vpsadbw horizontal sum per 64-bit lane,
 * scalar SWAR fallback for the tail.  No POPCNT, no AVX-512.
 */

    .section .rodata
    .align 32
.Lnibble_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f

    .text
    .globl popcount
    .type   popcount,@function
    .align 16

/* process 4 qwords located at \off bytes past the current index */
.macro PCNT4 off
    vmovdqu \off(%rsi,%rax,8), %ymm0        /* 4 input qwords            */
    vpsrlw  $4, %ymm0, %ymm2                /* high nibbles (shifted)    */
    vpand   %ymm4, %ymm0, %ymm1             /* low nibbles               */
    vpand   %ymm4, %ymm2, %ymm2             /* high nibbles              */
    vpshufb %ymm1, %ymm3, %ymm1             /* LUT lookup                */
    vpshufb %ymm2, %ymm3, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1             /* per-byte popcounts        */
    vpsadbw %ymm5, %ymm1, %ymm1             /* sum 8 bytes -> each qword */
    vmovdqu %ymm1, \off(%rdx,%rax,8)
.endm

popcount:
    xor     %eax, %eax                      /* i = 0 */

    vmovdqa .Lnibble_lut(%rip), %ymm3
    vmovdqa .Lmask0f(%rip), %ymm4
    vpxor   %xmm5, %xmm5, %xmm5

    /* ---- main loop: 8 elements per iteration ---- */
    mov     %rdi, %rcx
    and     $-8, %rcx                       /* n & ~7 */
    test    %rcx, %rcx
    jz      .Lblock4
    .align 16
.Lloop8:
    PCNT4   0
    PCNT4   32
    add     $8, %rax
    cmp     %rcx, %rax
    jb      .Lloop8

    /* ---- at most one block of 4 remains ---- */
.Lblock4:
    mov     %rdi, %r8
    sub     %rax, %r8
    cmp     $4, %r8
    jb      .Ltail_prep
    PCNT4   0
    add     $4, %rax

    /* ---- scalar SWAR tail (0..3 elements) ---- */
.Ltail_prep:
    cmp     %rdi, %rax
    jae     .Ldone
    movabs  $0x5555555555555555, %r10
    movabs  $0x3333333333333333, %r11
    movabs  $0x0f0f0f0f0f0f0f0f, %rcx
    .align 16
.Ltail_loop:
    mov     (%rsi,%rax,8), %r8
    mov     %r8, %r9
    shr     $1, %r9
    and     %r10, %r9
    sub     %r9, %r8                        /* pairs */
    mov     %r8, %r9
    shr     $2, %r9
    and     %r11, %r9
    and     %r11, %r8
    add     %r9, %r8                        /* nibbles */
    mov     %r8, %r9
    shr     $4, %r9
    add     %r9, %r8
    and     %rcx, %r8                       /* bytes (each <= 8) */
    mov     %r8, %r9
    shr     $8, %r9
    add     %r9, %r8
    mov     %r8, %r9
    shr     $16, %r9
    add     %r9, %r8
    mov     %r8, %r9
    shr     $32, %r9
    add     %r9, %r8
    movzbl  %r8b, %r8d                      /* total in low byte */
    mov     %r8, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
