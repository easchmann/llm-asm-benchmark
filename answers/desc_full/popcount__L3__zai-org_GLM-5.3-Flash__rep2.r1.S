/* void popcount(long n, const unsigned long *a, long *counts)        */
/* Counts the set bits of every 64-bit element of a into counts.      */
/* AVX2 byte-LUT popcount: 4 elements per vector loop, remainder in a */
/* 64-bit XMM loop. No AVX-512, no external calls.                    */

        .section .rodata
        .balign 32
.Llut:
        /* popcount of nibble values 0..15, duplicated per 64-bit lane */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibmask:
        /* 0x0f per byte, duplicated per 64-bit lane */
        .byte   15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
        .byte   15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15

        .text
        .globl  popcount
        .balign 16
popcount:
        /* rdi = n, rsi = a, rdx = counts */
        vmovdqu .Llut(%rip), %ymm1
        vmovdqu .Lnibmask(%rip), %ymm2
        vpxor   %xmm5, %xmm5, %xmm5     /* VEX encoding also clears ymm5 */
        movq    %rdi, %rcx
        testq   %rcx, %rcx
        jz      .Ldone
        cmpq    $4, %rcx
        jb      .Ltail

        shrq    $2, %rcx                /* number of 4-element blocks */
.Lvloop:
        vmovdqu (%rsi), %ymm0           /* 4 unsigned long elements */
        vpand   %ymm2, %ymm0, %ymm3     /* low nibble of each byte */
        vpsrlw  $4, %ymm0, %ymm4        /* value >> 4 */
        vpand   %ymm2, %ymm4, %ymm4     /* high nibble of each byte */
        vpshufb %ymm3, %ymm1, %ymm3     /* LUT lookup: low nibble popcounts */
        vpshufb %ymm4, %ymm1, %ymm4     /* LUT lookup: high nibble popcounts */
        vpaddb  %ymm4, %ymm3, %ymm3     /* byte popcounts (max 8, fits) */
        vpsadbw %ymm5, %ymm3, %ymm3     /* sum 8 bytes -> 64-bit count per lane */
        vmovdqu %ymm3, (%rdx)           /* 4 long results */
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $1, %rcx
        jne     .Lvloop

.Ltail:
        /* n & 3 remaining elements */
        movq    %rdi, %rcx
        andq    $3, %rcx
        jz      .Ldone
.Ltloop:
        movq    (%rsi), %rax
        vmovq   %rax, %xmm0
        vpand   %xmm2, %xmm0, %xmm3     /* low nibbles */
        vpsrlw  $4, %xmm0, %xmm4
        vpand   %xmm2, %xmm4, %xmm4     /* high nibbles */
        vpshufb %xmm3, %xmm1, %xmm3
        vpshufb %xmm4, %xmm1, %xmm4
        vpaddb  %xmm4, %xmm3, %xmm3     /* 8 byte popcounts */
        vpsadbw %xmm5, %xmm3, %xmm3     /* sum in bits 15:0 of lane 0 */
        vmovq   %xmm3, %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jne     .Ltloop

.Ldone:
        vzeroupper
        ret

        .section .note.GNU-stack,"",@progbits
