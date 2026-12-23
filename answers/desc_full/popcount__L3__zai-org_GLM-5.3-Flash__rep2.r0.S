/* void popcount(long n, const unsigned long *a, long *counts)      */
/* Counts set bits of every 64-bit element of a into counts.        */
/* AVX2 nibble-LUT popcount, 4 elements per iteration + 128-bit     */
/* remainder handling. No AVX-512, no external calls.               */

        .section .rodata
        .balign 32
.Llut:  /* popcount per nibble 0..15; duplicated across lanes       */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibmask: /* 0x0f per byte; duplicated across lanes                */
        .byte   15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
        .byte   15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15

        .text
        .globl  popcount
        .balign 16
popcount:
        /* rdi = n, rsi = a, rdx = counts                           */
        vmovdqu ymm1, [rip+.Llut]       /* nibble popcount LUT       */
        vmovdqu ymm2, [rip+.Lnibmask]   /* 0x0f per byte             */
        vpxor   xmm5, xmm5, xmm5        /* zero (VEX clears ymm5)    */
        mov     rcx, rdi
        test    rcx, rcx
        jz      .Ldone
        cmp     rcx, 4
        jb      .Ltail

        shr     rcx, 2                  /* number of 4-elem blocks   */
.Lvloop:
        vmovdqu ymm0, [rsi]             /* 4 uint64 elements         */
        vpand   ymm3, ymm0, ymm2        /* low nibble of each byte   */
        vpsrlw  ymm4, ymm0, 4           /* shift whole value >> 4    */
        vpand   ymm4, ymm4, ymm2        /* high nibble of each byte  */
        vpshufb ymm3, ymm1, ymm3        /* LUT: low nibble popcounts */
        vpshufb ymm4, ymm1, ymm4        /* LUT: high nibble popcounts*/
        vpaddb  ymm3, ymm3, ymm4        /* byte popcounts            */
        vpsadbw ymm3, ymm3, ymm5        /* sum 8 bytes -> bits 15:0  */
        vmovdqu [rdx], ymm3             /* 4 longs (max 64, fits)    */
        add     rsi, 32
        add     rdx, 32
        sub     rcx, 1
        jne     .Lvloop

.Ltail:                                 /* n & 3 remaining elements  */
        mov     rcx, rdi
        and     rcx, 3
        jz      .Ldone
.Ltloop:
        mov     rax, [rsi]
        vmovq   xmm0, rax
        vpand   xmm3, xmm0, xmm2        /* low nibbles               */
        vpsrlw  xmm4, xmm0, 4
        vpand   xmm4, xmm4, xmm2        /* high nibbles              */
        vpshufb xmm3, xmm1, xmm3
        vpshufb xmm4, xmm1, xmm4
        vpaddb  xmm3, xmm3, xmm4        /* 8 byte popcounts          */
        vpsadbw xmm3, xmm3, xmm5        /* sum in bits 15:0          */
        vmovq   rax, xmm3
        mov     [rdx], rax
        add     rsi, 8
        add     rdx, 8
        sub     rcx, 1
        jne     .Ltloop

.Ldone:
        vzeroupper
        ret

        .section .note.GNU-stack,"",@progbits
