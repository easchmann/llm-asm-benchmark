/* call-id: 313798
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * rdi = n, rsi = a, rdx = counts
 *
 * Main loop: 4 qwords at a time with the AVX2 nibble-lookup (PSHUFB)
 * popcount, then VPSADBW against zero to horizontally sum each
 * 8-byte group into its qword lane.
 * Tail: scalar SWAR popcount (no POPCNT instruction used).
 */

        .section .rodata
        .align 32
.Lnib:                                  /* popcount of each 4-bit nibble  */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .align 32
.Lmask:                                 /* low-nibble mask               */
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .text
        .globl popcount
        .type popcount, @function
popcount:
        xorl    %eax, %eax              /* i = 0 */
        movq    %rdi, %rcx
        subq    $4, %rcx                /* rcx = n - 4 */
        js      .Ltail                  /* n < 4 -> scalar only */

        vmovdqa .Lnib(%rip), %ymm3      /* nibble table (both lanes) */
        vmovdqa .Lmask(%rip), %ymm4     /* 0x0f broadcast */
        vpxor   %ymm5, %ymm5, %ymm5     /* zero */

        .align 16
.Lloop4:
        vmovdqu (%rsi,%rax,8), %ymm0    /* 4 x unsigned long */
        vpand   %ymm4, %ymm0, %ymm1     /* low nibbles  */
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm4, %ymm2, %ymm2     /* high nibbles */
        vpshufb %ymm1, %ymm3, %ymm1     /* table lookup */
        vpshufb %ymm2, %ymm3, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1     /* per-byte popcounts (max 8) */
        vpsadbw %ymm5, %ymm1, %ymm1     /* sum 8 bytes -> qword lane */
        vmovdqu %ymm1, (%rdx,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jle     .Lloop4

        vzeroupper

.Ltail:
        cmpq    %rdi, %rax
        jge     .Ldone
        movq    (%rsi,%rax,8), %r8

        /* SWAR 64-bit popcount */
        movq    %r8, %r9
        shrq    $1, %r9
        movabsq $0x5555555555555555, %r10
        andq    %r10, %r9
        subq    %r9, %r8                /* pairs */

        movabsq $0x3333333333333333, %r10
        movq    %r8, %r9
        shrq    $2, %r9
        andq    %r10, %r9
        andq    %r10, %r8
        addq    %r9, %r8                /* nibbles */

        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r9, %r8
        movabsq $0x0f0f0f0f0f0f0f0f, %r10
        andq    %r10, %r8               /* bytes */

        movabsq $0x0101010101010101, %r10
        imulq   %r10, %r8
        shrq    $56, %r8

        movq    %r8, (%rdx,%rax,8)
        incq    %rax
        jmp     .Ltail

.Ldone:
        ret
        .size popcount, .-popcount
        .section .note.GNU-stack,"",@progbits
