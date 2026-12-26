/* popcount: void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Vector path: 4 qwords at a time with AVX2 (nibble LUT via vpshufb + vpsadbw).
 * Tail path:   scalar SWAR popcount (no POPCNT instruction used).
 */

    .section .rodata
    .align 32
nib_lut:                            /* popcount of each 4-bit nibble, x2 lanes */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
lo_mask:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .align 8
m5555:
    .quad 0x5555555555555555
m3333:
    .quad 0x3333333333333333
m0f0f:
    .quad 0x0f0f0f0f0f0f0f0f
m0101:
    .quad 0x0101010101010101

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    xorl    %ecx, %ecx              /* i = 0 */
    movq    %rdi, %r8
    andq    $-4, %r8                /* vector limit = n & ~3 */
    jle     .Ltail                  /* nothing to do in vector loop */

    vmovdqa nib_lut(%rip), %ymm3    /* nibble table */
    vmovdqa lo_mask(%rip), %ymm4    /* 0x0f bytes */
    vpxor   %xmm5, %xmm5, %xmm5     /* zero */

    .align 16
.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0    /* 4 x u64 */
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm4, %ymm0, %ymm0     /* low nibbles  */
    vpand   %ymm4, %ymm1, %ymm1     /* high nibbles */
    vpshufb %ymm0, %ymm3, %ymm0     /* table lookup */
    vpshufb %ymm1, %ymm3, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0     /* per-byte popcounts (<= 8) */
    vpsadbw %ymm5, %ymm0, %ymm0     /* sum 8 bytes -> per-qword count */
    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    .align 16
.Lscalar:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r9
    shrq    $1, %r9
    andq    m5555(%rip), %r9
    subq    %r9, %rax               /* pairs */
    movq    %rax, %r9
    andq    m3333(%rip), %rax
    shrq    $2, %r9
    andq    m3333(%rip), %r9
    addq    %r9, %rax               /* nibbles */
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    andq    m0f0f(%rip), %rax       /* bytes */
    imulq   m0101(%rip), %rax
    shrq    $56, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar

.Ldone:
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
