/* =====================================================================
 *  void popcount(long n, const unsigned long *a, long *counts);
 *
 *      counts[i] = popcount64(a[i])        for 0 <= i < n
 *
 *  System V AMD64:   rdi = n,  rsi = a,  rdx = counts
 *
 *  Same SWAR algorithm on both paths:
 *
 *      x = x - ((x >> 1) & 0x5555555555555555)      /* 2-bit counts */
 *      x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
 *      x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f      /* byte counts  */
 *      popcount = sum of the 8 bytes of x
 *
 *  AVX path: 4 qwords per iteration.  VPSRLQ shifts inside 64-bit lanes,
 *  which is exactly what this sequence needs (the masks absorb the bits
 *  that shift in from the neighbouring byte), and VPSADBW does the final
 *  per-qword byte sum, so each 64-bit lane of the result already holds the
 *  64-bit value required by `counts`.
 *
 *  The scalar loop (fallback or 1..3 trailing words) uses the same sequence
 *  on a GPR.  No calls, no AVX-512.  GNU assembler, AT&T syntax.
 * ===================================================================== */

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        testq   %rdi, %rdi              /* contract says n >= 1; be safe */
        jle     .Lret

        pushq   %rbx                    /* CPUID clobbers EBX (callee-saved) */
        pushq   %rdx                    /* counts must survive CPUID/XGETBV  */

        /* ---- feature test: AVX + OSXSAVE + YMM OS state + AVX2 ---- */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        andl    $0x18000000, %ecx       /* ECX[27] OSXSAVE, ECX[28] AVX */
        cmpl    $0x18000000, %ecx
        jne     .Lno_avx

        xorl    %ecx, %ecx
        xgetbv                          /* XCR0 -> EDX:EAX */
        andl    $6, %eax                /* XMM (bit 1) and YMM (bit 2) */
        cmpl    $6, %eax
        jne     .Lno_avx

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* EBX[5] = AVX2 */
        jz      .Lno_avx

        /* ================== AVX fast path ================== */
        popq    %rdx
        popq    %rbx

        cmpq    $4, %rdi
        jb      .Lsmall                 /* 1..3 words: use the scalar loop */

        vmovdqa .Lm55(%rip), %ymm7
        vmovdqa .Lm33(%rip), %ymm8
        vmovdqa .Lm0f(%rip), %ymm9
        vpxor   %ymm6, %ymm6, %ymm6     /* zero for VPSADBW */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4 ( >= 1 ) */

        .p2align 4
.Lvec:
        vmovdqu (%rsi), %ymm0           /* x = 4 unsigned longs */

        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm7, %ymm1, %ymm1
        vpsubb  %ymm1, %ymm0, %ymm0     /* x = x - ((x >> 1) & 0x55..) */

        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm8, %ymm1, %ymm1
        vpand   %ymm8, %ymm0, %ymm2
        vpaddb  %ymm1, %ymm2, %ymm0     /* x = (x & 33..) + ((x >> 2) & 33..) */

        vpsrlq  $4, %ymm0, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0     /* x = x + (x >> 4)   */
        vpand   %ymm9, %ymm0, %ymm0     /* x = x & 0x0f..0f   -> byte counts */

        vpsadbw %ymm6, %ymm0, %ymm0     /* sum of 8 bytes of each 64-bit lane */
        vmovdqu %ymm0, (%rdx)           /* counts[i] = 0..64, zero-extended  */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

        vzeroupper

        movq    %rdi, %rcx
        andq    $3, %rcx                /* 0..3 words left */
        jz      .Lret                   /* rsi/rdx point at them */
        /* fall through to the scalar tail */

        .p2align 4
.Lscalar:
        movq    (%rsi), %rax

        movq    %rax, %r8
        shrq    $1, %r8
        movabsq $0x5555555555555555, %r9
        andq    %r9, %r8
        subq    %r8, %rax               /* x = x - ((x >> 1) & 0x55..) */

        movabsq $0x3333333333333333, %r9
        movq    %rax, %r8
        shrq    $2, %r8
        andq    %r9, %r8
        andq    %r9, %rax
        addq    %r8, %rax               /* x = (x & 33..) + ((x >> 2) & 33..) */

        movq    %rax, %r8
        shrq    $4, %r8
        addq    %r8, %rax               /* x = x + (x >> 4) */
        movabsq $0x0f0f0f0f0f0f0f0f, %r9
        andq    %r9, %rax               /* byte counts */

        movabsq $0x0101010101010101, %r9
        imulq   %r9, %rax
        shrq    $56, %rax               /* sum of the 8 bytes, 0..64 */

        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalar

.Lret:
        ret

.Lsmall:                        /* AVX available, but n < 4 */
        movq    %rdi, %rcx
        jmp     .Lscalar

.Lno_avx:                       /* no usable AVX support -> scalar for all */
        popq    %rdx
        popq    %rbx
        movq    %rdi, %rcx
        jmp     .Lscalar

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Lm55:
        .rep 4
        .quad 0x5555555555555555
        .endr
.Lm33:
        .rep 4
        .quad 0x3333333333333333
        .endr
.Lm0f:
        .rep 4
        .quad 0x0f0f0f0f0f0f0f0f
        .endr

        .section .note.GNU-stack,"",@progbits
