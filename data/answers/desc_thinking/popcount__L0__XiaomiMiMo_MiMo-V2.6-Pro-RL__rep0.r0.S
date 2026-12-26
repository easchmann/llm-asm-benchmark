/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * counts[i] = number of set bits in a[i],  0 <= i < n,   n >= 1
 *
 * System V AMD64 ABI:  rdi = n,  rsi = a,  rdx = counts.
 * 'a' and 'counts' do not overlap, counts is written only.
 *
 * Strategy
 * --------
 *  * The bulk of the array is processed 8 elements (64 bytes) at a time
 *    with AVX2.  For every byte the number of bits of its low and of its
 *    high nibble are read from a 16 byte table with VPSHUFB and added.
 *    The eight byte counts belonging to one element are merged into a
 *    single 64-bit count by VPSADBW (sum of absolute differences against
 *    zero == sum of the bytes), so the 256-bit result is exactly the four
 *    64-bit counts and can be stored straight into 'counts'.
 *  * The remaining elements (0..7 before the tail block, at most 3 after
 *    it) are counted with Kernighan's loop.
 *  * AVX2 presence (and OS support of the YMM state) is checked at run
 *    time with CPUID/XGETBV; without AVX2 the whole array is handled by
 *    the scalar routine.
 */

        .text

/*
 * One block: population counts of 4 consecutive elements
 * (*RSI .. *RSI+31) stored as 4 qwords at *RDX .. *RDX+31.
 * dst/tmp are ymm registers; ymm8 = nibble table, ymm9 = 0x0f mask,
 * ymm10 = zeros.
 */
        .macro  BLK off, dst, tmp
        vmovdqu     \off(%rsi), \dst
        vpsrlw      $4, \dst, \tmp          /* high nibbles (with junk) */
        vpand       %ymm9, \tmp, \tmp       /* high nibbles (clean)     */
        vpshufb     \tmp, %ymm8, \tmp       /* bits per high nibble     */
        vpand       %ymm9, \dst, \dst       /* low nibbles              */
        vpshufb     \dst, %ymm8, \dst       /* bits per low nibble      */
        vpaddb      \tmp, \dst, \dst        /* bits per byte            */
        vpsadbw     %ymm10, \dst, \dst      /* bits per 64-bit element  */
        vmovdqu     \dst, \off(%rdx)
        .endm

        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        pushq   %rbx                        /* CPUID clobbers it */

        /* ---- AVX2 available and YMM state saved by the OS? ---- */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx           /* ECX.27  OSXSAVE */
        jz      .Lnoavx2
        testl   $0x10000000, %ecx           /* ECX.28  AVX     */
        jz      .Lnoavx2
        xorl    %ecx, %ecx
        xgetbv                              /* EAX = XCR0      */
        andl    $6, %eax                    /* XMM and YMM state */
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
        addq    $64, %rdx
        subq    $8, %rcx
        jmp     .Lloop8

.Lrem:
        cmpq    $4, %rcx
        jb      .Lvecdone
        BLK     0, %ymm0, %ymm1
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
.Lvecdone:
        vzeroupper
        jmp     .Lscalar                    /* <= 3 elements left */

        /* =============== scalar fast fallback =============== */
.Lnoavx2:
        movq    %rdi, %rcx

        /* ---- remainder / no AVX2: Kernighan's bit loop ---- */
        .p2align 4
.Lscalar:
        testq   %rcx, %rcx
        je      .Ldone
.Lnext:
        movq    (%rsi), %r10
        xorl    %r8d, %r8d
        testq   %r10, %r10
        je      .Lstore
.Lbits:
        addq    $1, %r8
        leaq    -1(%r10), %r11
        andq    %r11, %r10                  /* v &= v - 1      */
        jnz     .Lbits
.Lstore:
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lnext
.Ldone:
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
