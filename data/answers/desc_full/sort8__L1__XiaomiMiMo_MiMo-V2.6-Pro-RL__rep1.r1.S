    .text

/* ------------------------------------------------------------------------
 *  Compare/exchange stages working on the four 64-bit lanes of one YMM
 *  register.  The permutation brings the two lanes of a pair next to each
 *  other, so that one compare and two blends produce the minimum and the
 *  maximum of every pair; the final blend decides, lane by lane, which of
 *  the two values stays in that lane (mask bit 1 -> max, mask bit 0 -> min).
 *
 *      CMP_ST1   lane pairs (0,1) and (2,3)
 *      CMP_ST2   lane pairs (0,2) and (1,3)
 *      CMP_ST3   lane pair  (1,2)
 *
 *      selector  lane0 lane1 lane2 lane3   usage
 *      0xCC       min   max   min   max    ascending   (ST1)
 *      0x33       max   min   max   min    descending  (ST1)
 *      0xF0       min   min   max   max    ascending   (ST2)
 *      0x0F       max   max   min   min    descending  (ST2)
 *      0x30       -     min   max   -      ascending   (ST3)
 *      0x0C       -     max   min   -      descending  (ST3)
 *
 *  Scratch registers: ymm2 (permuted copy), ymm4 (min), ymm5 (max),
 *  ymm6 (mask).
 * ---------------------------------------------------------------------- */

.macro  CMP_ST1 reg, sel             /* lane pairs (0,1) and (2,3) */
    vpermq      $177, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm6
    vpblendvb   %ymm6, %ymm2, \reg, %ymm4     /* min of each pair */
    vpblendvb   %ymm6, \reg, %ymm2, %ymm5     /* max of each pair */
    vpblendd    $\sel, %ymm5, %ymm4, \reg
.endm

.macro  CMP_ST2 reg, sel             /* lane pairs (0,2) and (1,3) */
    vpermq      $78, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm6
    vpblendvb   %ymm6, %ymm2, \reg, %ymm4
    vpblendvb   %ymm6, \reg, %ymm2, %ymm5
    vpblendd    $\sel, %ymm5, %ymm4, \reg
.endm

.macro  CMP_ST3 reg, sel             /* lane pair (1,2) */
    vpermq      $216, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm6
    vpblendvb   %ymm6, %ymm2, \reg, %ymm4
    vpblendvb   %ymm6, \reg, %ymm2, %ymm5
    vpblendd    $\sel, %ymm5, %ymm4, \reg
.endm

/* scalar compare/exchange:  \ra := min(a,b),  \rb := max(a,b) */
.macro  CMIN ra, rb, tmp
    movq        \ra, \tmp
    cmpq        \rb, \ra
    cmovg       \rb, \ra
    cmovg       \tmp, \rb
.endm

/* scalar compare/exchange, reversed (descending): \ra := max, \rb := min */
.macro  CMAX ra, rb, tmp
    movq        \ra, \tmp
    cmpq        \rb, \ra
    cmovl       \rb, \ra
    cmovl       \tmp, \rb
.endm

/* ------------------------------------------------------------------------
 *  void sort8(long n, long *a);      n in %rdi,  a in %rsi
 * ---------------------------------------------------------------------- */

    .globl  sort8
    .type   sort8, @function
    .p2align 4
sort8:
    pushq   %rbp
    pushq   %rbx

    movq    %rdi, %rbp                 /* n */
    shrq    $3, %rbp                   /* number of groups of eight */
    jbe     .Ldone

    movq    %rsi, %rdi                 /* a -> %rdi (array walker) */

    /* ---- is AVX2 usable (feature bit + OS keeps YMM state)? ---- */
    xorl    %eax, %eax
    cpuid                              /* eax = max basic leaf */
    cmpl    $7, %eax
    jb      .Lscalar

    movl    $1, %eax
    cpuid
    movl    %ecx, %edx
    andl    $0x0c000000, %edx          /* OSXSAVE (27) + AVX (28) */
    cmpl    $0x0c000000, %edx
    jne     .Lscalar

    xorl    %ecx, %ecx
    xgetbv
    andl    $6, %eax                   /* XMM (1) and YMM (2) in XCR0 */
    cmpl    $6, %eax
    jne     .Lscalar

    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $0x20, %ebx                /* AVX2 (ebx bit 5) */
    jz      .Lscalar

/* ------------------------------------------------------------------
 *  AVX2 path.  Per group of eight values:
 *      - x0..x3 sorted ascending, x4..x7 sorted descending,
 *      - the two halves form a bitonic sequence; compare x_i with y_i
 *        (min into the lower half, max into the upper half) -- this is
 *        exactly the pairs (i, i+4), i = 0..3,
 *      - both halves are bitonic again and are finished with the
 *        four element bitonic merge (0,2)(1,3) then (0,1)(2,3).
 * ------------------------------------------------------------------ */
.Lavx2_loop:
    vmovdqu     0(%rdi), %ymm0            /* x0 x1 x2 x3 */
    vmovdqu    32(%rdi), %ymm1            /* x4 x5 x6 x7 */

    /* first half : ascending */
    CMP_ST1     %ymm0, 0xCC               /* (0,1) (2,3) */
    CMP_ST2     %ymm0, 0xF0               /* (0,2) (1,3) */
    CMP_ST3     %ymm0, 0x30               /* (1,2)       */

    /* second half : descending */
    CMP_ST1     %ymm1, 0x33               /* (4,5) (6,7) */
    CMP_ST2     %ymm1, 0x0F               /* (4,6) (5,7) */
    CMP_ST3     %ymm1, 0x0C               /* (5,6)       */

    /* bitonic merge (i, i+4) */
    vpcmpgtq    %ymm1, %ymm0, %ymm6        /* mask = (x > y)       */
    vpblendvb   %ymm6, %ymm1, %ymm0, %ymm3 /* min -> lower half    */
    vpblendvb   %ymm6, %ymm0, %ymm1, %ymm1 /* max -> upper half    */

    /* both halves are bitonic: (0,2)(1,3) then (0,1)(2,3) */
    CMP_ST2     %ymm3, 0xF0
    CMP_ST1     %ymm3, 0xCC
    CMP_ST2     %ymm1, 0xF0
    CMP_ST1     %ymm1, 0xCC

    vmovdqu    %ymm3,  0(%rdi)
    vmovdqu    %ymm1, 32(%rdi)

    addq       $64, %rdi
    decq       %rbp
    jnz       .Lavx2_loop

    vzeroupper
    jmp       .Ldone

/* ------------------------------------------------------------------
 *  Portable scalar fallback (used when AVX2 / YMM state are not
 *  available).  Same sorting scheme with ordinary registers.
 *  %rdi = array pointer, %rbp = groups left, %rbx = scratch.
 * ------------------------------------------------------------------ */
.Lscalar:
.Lscalar_loop:
    movq    0(%rdi), %rax               /* x0 */
    movq    8(%rdi), %rcx               /* x1 */
    movq    16(%rdi), %rdx              /* x2 */
    movq    24(%rdi), %rsi              /* x3 */
    movq    32(%rdi), %r8               /* x4 */
    movq    40(%rdi), %r9               /* x5 */
    movq    48(%rdi), %r10              /* x6 */
    movq    56(%rdi), %r11              /* x7 */

    /* first half : ascending */
    CMIN    %rax, %rcx, %rbx            /* (0,1) */
    CMIN    %rdx, %rsi, %rbx            /* (2,3) */
    CMIN    %rax, %rdx, %rbx            /* (0,2) */
    CMIN    %rcx, %rsi, %rbx            /* (1,3) */
    CMIN    %rcx, %rdx, %rbx            /* (1,2) */

    /* second half : descending */
    CMAX    %r8, %r9,  %rbx             /* (4,5) */
    CMAX    %r10,%r11, %rbx             /* (6,7) */
    CMAX    %r8, %r10, %rbx             /* (4,6) */
    CMAX    %r9, %r11, %rbx             /* (5,7) */
    CMAX    %r9, %r10, %rbx             /* (5,6) */

    /* bitonic merge (i,i+4): minima into the lower half */
    CMIN    %rax, %r8,  %rbx
    CMIN    %rcx, %r9,  %rbx
    CMIN    %rdx, %r10, %rbx
    CMIN    %rsi, %r11, %rbx

    /* finish the lower half (ascending) */
    CMIN    %rax, %rcx, %rbx
    CMIN    %rdx, %rsi, %rbx
    CMIN    %rax, %rdx, %rbx
    CMIN    %rcx, %rsi, %rbx
    CMIN    %rcx, %rdx, %rbx

    /* finish the upper half (ascending) */
    CMIN    %r8, %r9,  %rbx
    CMIN    %r10,%r11, %rbx
    CMIN    %r8, %r10, %rbx
    CMIN    %r9, %r11, %rbx
    CMIN    %r9, %r10, %rbx

    movq    %rax, 0(%rdi)
    movq    %rcx, 8(%rdi)
    movq    %rdx, 16(%rdi)
    movq    %rsi, 24(%rdi)
    movq    %r8,  32(%rdi)
    movq    %r9,  40(%rdi)
    movq    %r10, 48(%rdi)
    movq    %r11, 56(%rdi)

    addq    $64, %rdi
    decq    %rbp
    jnz     .Lscalar_loop

.Ldone:
    popq    %rbx
    popq    %rbp
    ret
    .size   sort8, .-sort8
