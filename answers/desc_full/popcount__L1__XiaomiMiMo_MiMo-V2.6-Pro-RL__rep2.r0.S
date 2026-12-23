/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * counts[i] = number of one bits in a[i]      (i = 0 .. n-1)
 *
 * System V AMD64: rdi = n, rsi = a, rdx = counts
 *
 * Main path: AVX2, 4 elements per iteration, nibble LUT (vpshufb) popcount
 * + vpsadbw to reduce 4 byte counts to one 64-bit count per word.
 * Tail (n & 3) and a no-AVX2 machine use a portable SWAR loop.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        movq    %rdx, %r8                   /* counts survives CPUID */
        pushq   %rbx                        /* CPUID clobbers rbx */

        /* ---------- runtime check for AVX2 + OS XMM/YMM state ---------- */
        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $0x18000000, %eax           /* OSXSAVE (27) | AVX (28) */
        cmpl    $0x18000000, %eax
        jne     .Lnoavx2
        xorl    %ecx, %ecx
        movl    $0xd, %eax
        xgetbv
        andl    $6, %eax                    /* XMM | YMM state enabled */
        cmpl    $6, %eax
        jne     .Lnoavx2
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lnoavx2
        xorl    %ecx, %ecx
        movl    $7, %eax
        cpuid
        testl   $32, %ebx                   /* AVX2 = CPUID.7:EBX bit 5 */
        jz      .Lnoavx2

        popq    %rbx
        movq    %r8, %rdx
        jmp     .Lavx2

.Lnoavx2:
        popq    %rbx
        movq    %r8, %rdx
        movq    %rdi, %rax                  /* count = n */
        jmp     .Lscalar

        /* ------------------- AVX2 main loop (4 at a time) ------------------- */
.Lavx2:
        movq    %rdi, %rax
        andq    $3, %rax                    /* tail count = n & 3 */
        andq    $-4, %rdi
        leaq    (%rsi,%rdi,8), %r8          /* end of vectorised part of a */
        testq   %rdi, %rdi
        je      .Lvend

        vmovdqu .LC_nibmask(%rip), %ymm8
        vmovdqu .LC_lut(%rip), %ymm9
        vpxor   %ymm10, %ymm10, %ymm10

        .p2align 4
.Lvec:
        vmovdqu (%rsi), %ymm0               /* a[i..i+3] */
        vpand   %ymm8, %ymm0, %ymm1         /* low nibbles */
        vpsrlw  $4, %ymm0, %ymm0
        vpand   %ymm8, %ymm0, %ymm0         /* high nibbles */
        vpshufb %ymm1, %ymm9, %ymm1         /* popcount of the low nibbles  */
        vpshufb %ymm0, %ymm9, %ymm0         /* popcount of the high nibbles */
        vpaddb  %ymm1, %ymm0, %ymm0         /* popcount of every byte */
        vpsadbw %ymm10, %ymm0, %ymm0        /* sum 8 bytes -> count per 64-bit word */
        vmovdqu %ymm0, (%rdx)               /* counts[i..i+3] (top halves are 0) */
        addq    $32, %rsi
        addq    $32, %rdx
        cmpq    %r8, %rsi
        jb      .Lvec

.Lvend:
        vzeroupper

        /* -------- scalar tail (or whole array without AVX2) -------- */
.Lscalar:
        testq   %rax, %rax
        je      .Lscalar_done
        movabsq $0x5555555555555555, %r10
        movabsq $0x3333333333333333, %r11
.Lscalar_loop:
        movq    (%rsi), %r8
        addq    $8, %rsi
        movq    %r8, %r9
        shrq    $1, %r9
        andq    %r10, %r9
        subq    %r9, %r8                    /* x - ((x>>1) & 0x5555..) */
        movq    %r8, %r9
        shrq    $2, %r9
        andq    %r11, %r9
        andq    %r11, %r8
        addq    %r9, %r8                    /* popcount per nibble */
        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r9, %r8                    /* popcount per byte */
        movabsq $0x0f0f0f0f0f0f0f0f, %r9
        andq    %r9, %r8
        movabsq $0x0101010101010101, %r9
        imulq   %r9, %r8
        shrq    $56, %r8
        movq    %r8, (%rdx)
        addq    $8, %rdx
        decq    %rax
        jne     .Lscalar_loop
.Lscalar_done:
        ret

        .size   popcount, .-popcount

        .section .rodata
        .balign 32
.LC_nibmask:
        .fill   32, 1, 0x0f
.LC_lut:
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .section .note.GNU-stack,"",@progbits
