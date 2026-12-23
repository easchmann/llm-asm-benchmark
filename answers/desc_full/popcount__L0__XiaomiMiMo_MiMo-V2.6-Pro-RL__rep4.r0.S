/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   for (long i = 0; i < n; i++) counts[i] = popcount(a[i]);
 *
 * System V AMD64 ABI:  rdi = n,  rsi = a,  rdx = counts
 *
 * AVX2 kernel:  split every byte into two nibbles, look the popcount of
 * each nibble up in a 16-entry table with vpshufb, add the two tables to
 * get the popcount of every byte, then vpsadbw against zero adds the 8
 * byte counts of each 64-bit element and writes the sum into the low 16
 * bits of the corresponding 64-bit lane -- exactly the required long.
 *
 * The AVX2 path is only used when CPUID/XGETBV guarantee that the vector
 * instruction will not #UD; otherwise a scalar SWAR kernel is used.
 */

/* ---------------------------------------------------------------------------
 * swar_count: popcount of the quadword at \mem  ->  \dst
 *             scratch registers: \tmp, \k
 * --------------------------------------------------------------------------- */
        .macro  swar_count mem, dst, tmp, k
        movq    \mem, \dst
        movq    \dst, \tmp
        shrq    $1, \tmp
        movabsq $0x5555555555555555, \k
        andq    \k, \tmp
        subq    \tmp, \dst              /* each 2-bit group   */
        movq    \dst, \tmp
        shrq    $2, \tmp
        movabsq $0x3333333333333333, \k
        andq    \k, \tmp
        andq    \k, \dst
        addq    \tmp, \dst              /* each 4-bit group   */
        movq    \dst, \tmp
        shrq    $4, \tmp
        addq    \tmp, \dst
        movabsq $0x0f0f0f0f0f0f0f0f, \k
        andq    \k, \dst                /* each byte          */
        movabsq $0x0101010101010101, \k
        imulq   \k, \dst
        shrq    $56, \dst
        .endm

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4

popcount:
        pushq   %rbx

        /* ---- is AVX2 usable here? ---- */
        xorl    %eax, %eax
        cpuid                           /* max basic leaf  */
        cmpl    $7, %eax
        jb      .Lno_avx2

        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $0x18000000, %eax       /* OSXSAVE (27) | AVX (28) */
        cmpl    $0x18000000, %eax
        jne     .Lno_avx2

        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XCR0: SSE state | YMM state */
        cmpl    $6, %eax
        jne     .Lno_avx2

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 (leaf 7, EBX bit 5) */
        jz      .Lno_avx2

        popq    %rbx
        jmp     .Lavx2

.Lno_avx2:
        popq    %rbx

/* ============================== scalar kernel ============================== */
.Lscalar:
        movq    %rdi, %rcx
        testq   %rcx, %rcx
        jz      .Lscalar_done
        .p2align 4
.Lscalar_loop:
        swar_count (%rsi), %r8, %r9, %r10
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalar_loop
.Lscalar_done:
        ret

/* =============================== AVX2 kernel ============================== */
        .p2align 4
.Lavx2:
        movq    %rdi, %rcx
        andq    $7, %rcx                /* 0..7 elements for the scalar head */
        subq    %rcx, %rdi              /* rest is a multiple of 8           */

        testq   %rcx, %rcx
        jz      .Lavx2_vec
        .p2align 4
.Lavx2_head:
        swar_count (%rsi), %r8, %r9, %r10
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lavx2_head

.Lavx2_vec:
        vmovdqu .Ltable(%rip), %ymm8    /* 32-byte copy of the nibble table   */
        vmovdqu .Lmask(%rip), %ymm12    /* 0x0f in every byte                 */
        vpxor   %ymm9, %ymm9, %ymm9     /* zero for vpsadbw                   */

        testq   %rdi, %rdi
        jz      .Lavx2_ret

        .p2align 4
.Lavx2_loop:
        vmovdqu   0(%rsi), %ymm0
        vmovdqu   32(%rsi), %ymm1
        addq      $64, %rsi

        vpsrlw    $4, %ymm0, %ymm2      /* high nibbles  */
        vpsrlw    $4, %ymm1, %ymm3
        vpand     %ymm12, %ymm0, %ymm0  /* low  nibbles  */
        vpand     %ymm12, %ymm2, %ymm2
        vpand     %ymm12, %ymm1, %ymm1
        vpand     %ymm12, %ymm3, %ymm3

        vpshufb   %ymm0, %ymm8, %ymm0   /* popcount of low  nibbles */
        vpshufb   %ymm2, %ymm8, %ymm2   /* popcount of high nibbles */
        vpshufb   %ymm1, %ymm8, %ymm1
        vpshufb   %ymm3, %ymm8, %ymm3

        vpaddb    %ymm2, %ymm0, %ymm0   /* popcount of each byte    */
        vpaddb    %ymm3, %ymm1, %ymm1

        vpsadbw   %ymm9, %ymm0, %ymm0   /* sum per 64-bit lane      */
        vpsadbw   %ymm9, %ymm1, %ymm1

        vmovdqu   %ymm0, 0(%rdx)        /* 4 longs == 4 popcounts   */
        vmovdqu   %ymm1, 32(%rdx)
        addq      $64, %rdx

        subq      $8, %rdi
        jnz       .Lavx2_loop

.Lavx2_ret:
        vzeroupper
        ret

        .size   popcount, .-popcount

/* -------------------------------- constants -------------------------------- */
        .section .rodata
        .align 32
.Ltable:                                /* popcount of 0..15, twice (per lane) */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
        .fill 32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
