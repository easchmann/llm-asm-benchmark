/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = number of set bits in a[i],  0 <= i < n,  n >= 1
 *
 * System V AMD64: rdi = n, rsi = a, rdx = counts.
 *
 * NOTE:  CPUID (used for the AVX2 feature test) destroys %rax/%rbx/%rcx/%rdx,
 * so the counts pointer is immediately moved to the callee-saved %r12.
 * That was the bug of the previous version (writes went to a dead %rdx).
 *
 * Strategy
 * --------
 *  * Bulk: 8 elements (64 bytes) per iteration with AVX2.  Per byte, the bit
 *    counts of low and high nibble are looked up with VPSHUFB and added;
 *    VPSADBW against zero sums the eight byte counts of every element into
 *    one 64-bit count, so the ymm register already holds the four 64-bit
 *    counts and is stored straight into 'counts'.
 *  * Tail: up to 4 elements by one vector block, then the scalar loop.
 *  * Scalar: SWAR popcount.
 *  * AVX2 (and OS YMM state support) is verified at run time; otherwise the
 *    whole array is processed by the scalar loop.
 */

        .text

/*
 * One AVX2 block: popcounts of 4 elements (32 bytes at \off(%rsi))
 * into 4 qwords at \off(%r12).
 * ymm8 = nibble bit-count table, ymm9 = 0x0f per byte, ymm10 = zero.
 */
        .macro  BLK off, dst, tmp
        vmovdqu     \off(%rsi), \dst
        vpsrlw      $4, \dst, \tmp          /* high nibbles (with junk)  */
        vpand       %ymm9, \tmp, \tmp       /* high nibbles (clean)      */
        vpshufb     \tmp, %ymm8, \tmp       /* bits per high nibble      */
        vpand       %ymm9, \dst, \dst       /* low nibbles               */
        vpshufb     \dst, %ymm8, \dst       /* bits per low nibble       */
        vpaddb      \tmp, \dst, \dst        /* bits per byte             */
        vpsadbw     %ymm10, \dst, \dst      /* bits per 64-bit element   */
        vmovdqu     \dst, \off(%r12)
        .endm

        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        pushq   %rbx                        /* CPUID destroys it */
        pushq   %r12
        movq    %rdx, %r12                  /* counts survives CPUID  */

        /* ---- AVX2 available and YMM state saved by the OS? ---- */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x08000000, %ecx           /* ECX.27  OSXSAVE */
        jz      .Lnoavx2
        testl   $0x10000000, %ecx           /* ECX.28  AVX     */
        jz      .Lnoavx2
        xorl    %ecx, %ecx
        xgetbv                              /* EAX = XCR0      */
        andl    $6, %eax                    /* XMM + YMM state */
        cmpl    $6, %eax
        jne     .Lnoavx2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx                 /* EBX.5   AVX2    */
        jz      .Lnoavx2

        /* ==================== AVX2 main path ==================== */
        vmovdqu .Ltab(%rip), %ymm8          /* nibble -> #bits */
        vmovdqu .Lm0f(%rip), %ymm9          /* 0x0f per byte   */
        vpxor   %ymm10, %ymm10, %ymm10      /* zeros           */

        movq    %rdi, %rcx                  /* elements left   */
        .p2align 4
.Lloop8:
        cmpq    $8, %rcx
        jb      .Lrem
        BLK     0,  %ymm0, %ymm1
        BLK     32, %ymm2, %ymm3
        addq    $64, %rsi
        addq    $64, %r12
        subq    $8, %rcx
        jmp     .Lloop8

.Lrem:
        cmpq    $4, %rcx
        jb      .Lvecdone
        BLK     0, %ymm0, %ymm1
        addq    $32, %rsi
        addq    $32, %r12
        subq    $4, %rcx
.Lvecdone:
        vzeroupper
        jmp     .Lscalar                    /* <= 3 elements left */

        /* ============= fallback / tail: scalar SWAR ============= */
.Lnoavx2:
        movq    %rdi, %rcx

.Lscalar:
        movabs  $0x5555555555555555, %r8
        movabs  $0x3333333333333333, %r9
        movabs  $0x0f0f0f0f0f0f0f0f, %r10
        movabs  $0x0101010101010101, %r11

        testq   %rcx, %rcx
        je      .Ldone
        .p2align 4
.Lnext:
        movq    (%rsi), %rax
        movq    %rax, %rdx
        shrq    $1, %rdx
        andq    %r8, %rdx
        subq    %rdx, %rax                  /* 2-bit groups   */
        movq    %rax, %rdx
        andq    %r9, %rdx
        shrq    $2, %rax
        andq    %r9, %rax
        addq    %rdx, %rax                  /* 4-bit groups   */
        movq    %rax, %rdx
        shrq    $4, %rdx
        addq    %rdx, %rax
        andq    %r10, %rax                  /* 8-bit groups   */
        imulq   %r11, %rax
        shrq    $56, %rax                   /* total count    */
        movq    %rax, (%r12)
        addq    $8, %rsi
        addq    $8, %r12
        decq    %rcx
        jnz     .Lnext
.Ldone:
        popq    %r12
        popq    %rbx
        ret
        .size   popcount, .-popcount

/* ------------------------- constants ------------------------- */
        .section .rodata
        .balign 32
.Ltab:
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .balign 32
.Lm0f:
        .fill   32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
