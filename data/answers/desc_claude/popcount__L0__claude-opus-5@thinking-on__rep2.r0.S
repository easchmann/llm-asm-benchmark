/* popcount: void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Main loop: AVX2, 4 qwords per iteration, using the nibble-LUT (pshufb)
 * popcount followed by vpsadbw to horizontally sum the 8 byte-counts of
 * each qword.  Tail: scalar v &= v-1 loop.
 */

    .section .rodata
    .align 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
.Lmask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .text
    .globl popcount
    .type popcount, @function
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax              /* i = 0 */
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* vectorized element count */
    jz      .Ltail

    vmovdqa .Llut(%rip), %ymm3      /* nibble popcount table */
    vmovdqa .Lmask(%rip), %ymm4     /* 0x0f broadcast */
    vpxor   %xmm5, %xmm5, %xmm5     /* zero */

    .align 16
.Lloop:
    vmovdqu (%rsi,%rax,8), %ymm0    /* 4 x unsigned long */
    vpand   %ymm4, %ymm0, %ymm1     /* low nibbles  */
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm4, %ymm0, %ymm2     /* high nibbles */
    vpshufb %ymm1, %ymm3, %ymm1     /* popcnt(low)  */
    vpshufb %ymm2, %ymm3, %ymm2     /* popcnt(high) */
    vpaddb  %ymm2, %ymm1, %ymm1     /* per-byte popcount, max 8 */
    vpsadbw %ymm5, %ymm1, %ymm1     /* sum 8 bytes -> qword lane */
    vmovdqu %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop

    vzeroupper

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone

    .align 16
.Ltloop:
    movq    (%rsi,%rax,8), %r8
    xorl    %r9d, %r9d
.Lbits:
    testq   %r8, %r8
    jz      .Lstore
    leaq    -1(%r8), %r10
    andq    %r10, %r8
    incq    %r9
    jmp     .Lbits
.Lstore:
    movq    %r9, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltloop

.Ldone:
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
