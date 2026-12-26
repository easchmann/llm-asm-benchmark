/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 *   counts[i] = number of set bits in a[i],  0 <= i < n
 *
 * System V AMD64:  n -> %rdi,  a -> %rsi,  counts -> %rdx
 *
 *   - AVX2 path (if available): 8 elements / iteration,
 *     nibble lookup with VPSHUFB + VPSADBW horizontal byte sum.
 *   - SSE2 path (always present on x86-64): 4 elements / iteration,
 *     SWAR byte popcount + PSADBW.
 *   - Left-over elements: 64-bit SWAR popcount in GPRs.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4

popcount:
        pushq   %rbx                    /* CPUID clobbers %rbx (callee-saved) */

        movq    %rdi, %r8               /* n       */
        movq    %rsi, %r9               /* a       */
        movq    %rdx, %r10              /* counts  */

        /* ---------------- AVX2 availability test ---------------- */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx       /* OSXSAVE */
        jz      .Lsse2
        testl   $0x10000000, %ecx       /* AVX     */
        jz      .Lsse2
        xorl    %ecx, %ecx
        xgetbv                          /* %edx:%eax = XCR0      */
        andl    $0x6, %eax              /* XMM (bit1) + YMM (bit2) */
        cmpl    $0x6, %eax
        jne     .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 */
        jz      .Lsse2

        /* =============== AVX2: 8 elements per iteration =============== */
.Lavx2:
        vmovdqu .Lmask0f(%rip), %ymm4
        vmovdqu .Llut(%rip), %ymm5
        vpxor   %ymm6, %ymm6, %ymm6             /* zero */

        movq    %r8, %r11
        shrq    $3, %r11                        /* count of 8-element blocks */
        testq   %r11, %r11
        jz      .Lavx2_tail

.Lavx2_loop:
        vmovdqu (%r9), %ymm0
        vmovdqu 32(%r9), %ymm1

        vpsrlq  $4, %ymm0, %ymm2                /* high nibbles      */
        vpsrlq  $4, %ymm1, %ymm3
        vpand   %ymm4, %ymm2, %ymm2
        vpand   %ymm4, %ymm3, %ymm3
        vpand   %ymm4, %ymm0, %ymm0             /* low  nibbles      */
        vpand   %ymm4, %ymm1, %ymm1

        vpshufb %ymm2, %ymm5, %ymm2             /* lut[high]         */
        vpshufb %ymm3, %ymm5, %ymm3
        vpshufb %ymm0, %ymm5, %ymm0             /* lut[low]          */
        vpshufb %ymm1, %ymm5, %ymm1

        vpaddb  %ymm2, %ymm0, %ymm0             /* popcount per byte */
        vpaddb  %ymm3, %ymm1, %ymm1

        vpsadbw %ymm6, %ymm0, %ymm0             /* sum bytes in qwords */
        vpsadbw %ymm6, %ymm1, %ymm1

        vmovdqu %ymm0, (%r10)
        vmovdqu %ymm1, 32(%r10)

        addq    $64, %r9
        addq    $64, %r10
        decq    %r11
        jnz     .Lavx2_loop

.Lavx2_tail:
        vzeroupper
        andq    $7, %r8
        jnz     .Lscalar
        jmp     .Lexit

        /* =============== SSE2: 4 elements per iteration =============== */
.Lsse2:
        movdqu  .Lmask55(%rip), %xmm5
        movdqu  .Lmask33(%rip), %xmm6
        movdqu  .Lmask0f(%rip), %xmm7
        pxor    %xmm4, %xmm4                    /* zero */

        movq    %r8, %r11
        shrq    $2, %r11
        testq   %r11, %r11
        jz      .Lsse2_tail

.Lsse2_loop:
        movdqu  (%r9), %xmm0
        movdqu  16(%r9), %xmm1

        movdqa  %xmm0, %xmm2                    /* x - ((x>>1) & 0x55..) */
        movdqa  %xmm1, %xmm3
        psrlq   $1, %xmm2
        psrlq   $1, %xmm3
        pand    %xmm5, %xmm2
        pand    %xmm5, %xmm3
        psubb   %xmm2, %xmm0
        psubb   %xmm3, %xmm1

        movdqa  %xmm0, %xmm2                    /* (x&0x33..) + ((x>>2)&0x33..) */
        movdqa  %xmm1, %xmm3
        psrlq   $2, %xmm2
        psrlq   $2, %xmm3
        pand    %xmm6, %xmm2
        pand    %xmm6, %xmm3
        pand    %xmm6, %xmm0
        pand    %xmm6, %xmm1
        paddb   %xmm2, %xmm0
        paddb   %xmm3, %xmm1

        movdqa  %xmm0, %xmm2                    /* (x + (x>>4)) & 0x0f.. */
        movdqa  %xmm1, %xmm3
        psrlq   $4, %xmm2
        psrlq   $4, %xmm3
        paddb   %xmm2, %xmm0
        paddb   %xmm3, %xmm1
        pand    %xmm7, %xmm0
        pand    %xmm7, %xmm1

        psadbw  %xmm4, %xmm0                    /* sums per 64-bit lane */
        psadbw  %xmm4, %xmm1
        movdqu  %xmm0, (%r10)
        movdqu  %xmm1, 16(%r10)

        addq    $32, %r9
        addq    $32, %r10
        decq    %r11
        jnz     .Lsse2_loop

.Lsse2_tail:
        andq    $3, %r8
        jnz     .Lscalar
        jmp     .Lexit

        /* =============== scalar SWAR popcount (tail) =============== */
.Lscalar:
        testq   %r8, %r8
        jz      .Lexit

.Lscalar_loop:
        movq    (%r9), %rax

        movq    %rax, %rcx
        shrq    $1, %rcx
        movabsq $0x5555555555555555, %rdx
        andq    %rdx, %rcx
        subq    %rcx, %rax

        movq    %rax, %rcx
        movabsq $0x3333333333333333, %rdx
        andq    %rdx, %rax
        shrq    $2, %rcx
        andq    %rdx, %rcx
        addq    %rcx, %rax

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        movabsq $0x0f0f0f0f0f0f0f0f, %rdx
        andq    %rdx, %rax

        movabsq $0x0101010101010101, %rdx
        imulq   %rdx, %rax
        shrq    $56, %rax

        movq    %rax, (%r10)
        addq    $8, %r9
        addq    $8, %r10
        decq    %r8
        jnz     .Lscalar_loop

.Lexit:
        popq    %rbx
        ret

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Lmask0f:
        .fill   32, 1, 0x0f
.Lmask55:
        .quad   0x5555555555555555
        .quad   0x5555555555555555
.Lmask33:
        .quad   0x3333333333333333
        .quad   0x3333333333333333
.Llut:
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .section .note.GNU-stack,"",@progbits
