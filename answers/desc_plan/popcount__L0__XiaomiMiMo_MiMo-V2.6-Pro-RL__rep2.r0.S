        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        /* %rdi = n, %rsi = a, %rdx = counts */
        movq    %rdi, %rcx          /* rcx = n            */
        shrq    $2, %rcx            /* rcx = n / 4        */
        andq    $3, %rdi            /* rdi = n & 3 (rem)  */

        /* constants: one 8-byte pattern repeated 4 times per 32-byte block */
        vmovdqu k1(%rip), %ymm0     /* 0x5555...5555 */
        vmovdqu k2(%rip), %ymm1     /* 0x3333...3333 */
        vmovdqu k3(%rip), %ymm2     /* 0x0F0F...0F0F */
        vpxor   %ymm3, %ymm3, %ymm3 /* zero */

        testq   %rcx, %rcx
        jz      .Ltail              /* n < 4: skip the vector loop */

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm4       /* 4 x unsigned long */

        vpsrlq  $1, %ymm4, %ymm5
        vpand   %ymm0, %ymm5, %ymm5
        vpsubq  %ymm5, %ymm4, %ymm4 /* x = x - ((x>>1) & 0x55..)        */

        vpsrlq  $2, %ymm4, %ymm5
        vpand   %ymm1, %ymm4, %ymm4
        vpand   %ymm1, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm4, %ymm4 /* (x & 0x33..) + ((x>>2) & 0x33..) */

        vpsrlq  $4, %ymm4, %ymm5
        vpaddq  %ymm5, %ymm4, %ymm4
        vpand   %ymm2, %ymm4, %ymm4 /* nibble sums, one value 0..8 per byte */

        vpsadbw %ymm3, %ymm4, %ymm4 /* byte sum per 64-bit lane, upper bits 0 */
        vmovdqu %ymm4, (%rdx)       /* store 4 x long counts */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop

.Ltail:
        testb   $2, %dil
        jz      .Lsingle            /* 0 or 1 element left */

        /* two elements left: same algorithm at 128-bit width */
        vmovdqu (%rsi), %xmm4       /* 2 x unsigned long */

        vpsrlq  $1, %xmm4, %xmm5
        vpand   %xmm0, %xmm5, %xmm5
        vpsubq  %xmm5, %xmm4, %xmm4

        vpsrlq  $2, %xmm4, %xmm5
        vpand   %xmm1, %xmm4, %xmm4
        vpand   %xmm1, %xmm5, %xmm5
        vpaddq  %xmm5, %xmm4, %xmm4

        vpsrlq  $4, %xmm4, %xmm5
        vpaddq  %xmm5, %xmm4, %xmm4
        vpand   %xmm2, %xmm4, %xmm4

        vpsadbw %xmm3, %xmm4, %xmm4
        vmovdqu %xmm4, (%rdx)       /* store 2 x long counts */

        addq    $16, %rsi
        addq    $16, %rdx

.Lsingle:
        testb   $1, %dil
        jz      .Ldone

        /* one element left: Kernighan's loop, exactly as in the reference */
        movq    (%rsi), %rax        /* v = a[last] */
        xorl    %r8d, %r8d          /* c = 0 */
.Lbitloop:
        testq   %rax, %rax
        jz      .Lstore
        leaq    -1(%rax), %r9       /* v - 1 */
        andq    %r9, %rax           /* v &= v - 1 */
        incq    %r8                 /* c++ */
        jmp     .Lbitloop
.Lstore:
        movq    %r8, (%rdx)         /* counts[last] = c */

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
k1:     .quad   0x5555555555555555, 0x5555555555555555
        .quad   0x5555555555555555, 0x5555555555555555
        .p2align 5
k2:     .quad   0x3333333333333333, 0x3333333333333333
        .quad   0x3333333333333333, 0x3333333333333333
        .p2align 5
k3:     .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

        .section .note.GNU-stack,"",@progbits
