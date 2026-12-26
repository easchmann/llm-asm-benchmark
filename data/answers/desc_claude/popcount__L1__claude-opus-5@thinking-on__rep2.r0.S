/* call-id: 283454 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * AVX2 implementation: per-nibble table lookup (vpshufb) followed by
 * vpsadbw to horizontally sum the byte counts inside each 64-bit lane.
 */

        .section .rodata
        .p2align 5
.LnibbleTable:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .p2align 5
.Lmask0f:
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .text
        .globl  popcount
        .type   popcount,@function
popcount:
        testq   %rdi, %rdi
        jle     .Lret                       /* nothing to do */

        vmovdqa .LnibbleTable(%rip), %ymm6  /* nibble -> popcount table   */
        vmovdqa .Lmask0f(%rip), %ymm7       /* 0x0f broadcast             */
        vpxor   %xmm5, %xmm5, %xmm5         /* zero                       */

        xorl    %eax, %eax                  /* i = 0 */
        movq    %rdi, %rcx
        andq    $-8, %rcx                   /* number of elems done by 8-wide loop */
        jz      .Ltail4

        .p2align 4
.Lloop8:
        vmovdqu (%rsi,%rax,8), %ymm0        /* a[i..i+3]   */
        vmovdqu 32(%rsi,%rax,8), %ymm1      /* a[i+4..i+7] */

        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm7, %ymm0, %ymm0         /* low nibbles  */
        vpand   %ymm7, %ymm2, %ymm2         /* high nibbles */
        vpshufb %ymm0, %ymm6, %ymm0
        vpshufb %ymm2, %ymm6, %ymm2
        vpaddb  %ymm2, %ymm0, %ymm0         /* per-byte popcounts */
        vpsadbw %ymm5, %ymm0, %ymm0         /* sum bytes per qword */

        vpsrlw  $4, %ymm1, %ymm3
        vpand   %ymm7, %ymm1, %ymm1
        vpand   %ymm7, %ymm3, %ymm3
        vpshufb %ymm1, %ymm6, %ymm1
        vpshufb %ymm3, %ymm6, %ymm3
        vpaddb  %ymm3, %ymm1, %ymm1
        vpsadbw %ymm5, %ymm1, %ymm1

        vmovdqu %ymm0, (%rdx,%rax,8)
        vmovdqu %ymm1, 32(%rdx,%rax,8)

        addq    $8, %rax
        cmpq    %rcx, %rax
        jb      .Lloop8

.Ltail4:
        movq    %rdi, %r8
        subq    %rax, %r8                   /* remaining elements (0..7) */
        cmpq    $4, %r8
        jb      .Lscalar

        vmovdqu (%rsi,%rax,8), %ymm0
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm7, %ymm0, %ymm0
        vpand   %ymm7, %ymm2, %ymm2
        vpshufb %ymm0, %ymm6, %ymm0
        vpshufb %ymm2, %ymm6, %ymm2
        vpaddb  %ymm2, %ymm0, %ymm0
        vpsadbw %ymm5, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx,%rax,8)
        addq    $4, %rax

        .p2align 4
.Lscalar:
        cmpq    %rdi, %rax
        jae     .Lout

        vmovq   (%rsi,%rax,8), %xmm0        /* zero-extended single qword */
        vpsrlw  $4, %xmm0, %xmm2
        vpand   %xmm7, %xmm0, %xmm0
        vpand   %xmm7, %xmm2, %xmm2
        vpshufb %xmm0, %xmm6, %xmm0
        vpshufb %xmm2, %xmm6, %xmm2
        vpaddb  %xmm2, %xmm0, %xmm0
        vpsadbw %xmm5, %xmm0, %xmm0
        vmovq   %xmm0, (%rdx,%rax,8)

        incq    %rax
        jmp     .Lscalar

.Lout:
        vzeroupper
.Lret:
        ret
        .size   popcount, .-popcount
        .section .note.GNU-stack,"",@progbits
