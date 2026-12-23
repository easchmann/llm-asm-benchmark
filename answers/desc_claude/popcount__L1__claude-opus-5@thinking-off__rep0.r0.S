    .text
    .globl popcount
    .type popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n       (>= 1)
 *   rsi = a       (const unsigned long *, n elements)
 *   rdx = counts  (long *, n elements, write-only)
 *
 * Main loop: AVX2 nibble-lookup popcount, 4 qwords per iteration.
 *   - split each byte into low/high nibbles
 *   - vpshufb against a 16-entry nibble-popcount table
 *   - vpaddb gives a popcount per byte (0..8)
 *   - vpsadbw against zero sums the 8 bytes of each qword lane,
 *     producing the four 64-bit results directly.
 *
 * Tail (and CPUs without AVX2): scalar SWAR popcount.
 *
 * Uses only SSE2/AVX/AVX2 instructions; calls no other function.
 */
popcount:
    testq   %rdi, %rdi
    jle     .Lret

    /* ---------------- AVX2 feature detection ---------------- */
    pushq   %rbx
    movq    %rdi, %r8                   /* save n      */
    movq    %rsi, %r9                   /* save a      */
    movq    %rdx, %r10                  /* save counts */

    xorl    %eax, %eax
    cpuid                               /* highest leaf in eax */
    cmpl    $7, %eax
    jb      .Lno_avx2

    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $0x08000000, %ecx           /* CPUID.1:ECX.OSXSAVE */
    je      .Lno_avx2
    testl   $0x10000000, %ecx           /* CPUID.1:ECX.AVX     */
    je      .Lno_avx2

    xorl    %ecx, %ecx
    xgetbv                              /* XCR0 -> edx:eax */
    andl    $6, %eax                    /* XMM + YMM state */
    cmpl    $6, %eax
    jne     .Lno_avx2

    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $0x20, %ebx                 /* CPUID.7.0:EBX.AVX2 */
    je      .Lno_avx2

    popq    %rbx
    movq    %r8,  %rdi
    movq    %r9,  %rsi
    movq    %r10, %rdx
    jmp     .Lavx2_path

.Lno_avx2:
    popq    %rbx
    movq    %r8,  %rdi
    movq    %r9,  %rsi
    movq    %r10, %rdx
    jmp     .Lscalar_entry

/* ========================== AVX2 path ========================== */
.Lavx2_path:
    vmovdqa .Lmask_0f(%rip), %ymm5      /* 0x0f in every byte      */
    vmovdqa .Llut(%rip),     %ymm6      /* nibble popcount table   */
    vpxor   %xmm7, %xmm7, %xmm7         /* zero for vpsadbw        */

    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* rcx = n & ~3 */
    xorl    %eax, %eax                  /* rax = i = 0  */
    testq   %rcx, %rcx
    je      .Lavx2_tail

.Lavx2_loop:
    vmovdqu (%rsi,%rax,8), %ymm0        /* a[i..i+3] */

    vpand   %ymm5, %ymm0, %ymm1         /* low nibbles  */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2         /* high nibbles */

    vpshufb %ymm1, %ymm6, %ymm1
    vpshufb %ymm2, %ymm6, %ymm2

    vpaddb  %ymm2, %ymm1, %ymm1         /* per-byte popcount */
    vpsadbw %ymm7, %ymm1, %ymm1         /* per-qword sum      */

    vmovdqu %ymm1, (%rdx,%rax,8)        /* counts[i..i+3] */

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lavx2_loop

.Lavx2_tail:
    vzeroupper
    cmpq    %rdi, %rax
    jae     .Lret
    leaq    (%rsi,%rax,8), %rsi         /* &a[i]      */
    leaq    (%rdx,%rax,8), %rdx         /* &counts[i] */
    subq    %rax, %rdi                  /* 1..3 left  */
    /* fall through */

/* ======================= scalar SWAR path =======================
 * rdi = remaining element count (>0), rsi = a, rdx = counts
 */
.Lscalar_entry:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11
    xorl    %eax, %eax                  /* i = 0 */

.Lscalar_loop:
    movq    (%rsi,%rax,8), %rcx         /* x */

    /* x -= (x >> 1) & 0x5555555555555555 */
    movq    %rcx, %r9                   /* temp uses: see note */
    shrq    $1, %r9
    andq    %r8, %r9
    subq    %r9, %rcx

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movabsq $0x3333333333333333, %r9
    movq    %rcx, %r8
    andq    %r9, %r8
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %r8, %rcx

    /* x = (x + (x >> 4)) & 0x0f0f... */
    movq    %rcx, %r8
    shrq    $4, %r8
    addq    %r8, %rcx
    andq    %r10, %rcx

    /* x = (x * 0x0101010101010101) >> 56 */
    imulq   %r11, %rcx
    shrq    $56, %rcx

    movq    %rcx, (%rdx,%rax,8)

    /* restore the 0x5555... constant clobbered above */
    movabsq $0x5555555555555555, %r8

    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Lret:
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 32
.Lmask_0f:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
