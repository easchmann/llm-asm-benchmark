/*
 * sort8.S
 *
 * void sort8(long n, long *a)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *   rdi = n   (number of long elements, positive multiple of 8)
 *   rsi = a   (array of signed 64-bit integers, sorted in place)
 *
 * For every group of 8 consecutive elements a[8k .. 8k+7] the elements
 * are rearranged into ascending order.  A fixed bitonic sorting network
 * (24 compare/exchange operations for 8 inputs) is applied in registers
 * using conditional moves, so no memory traffic occurs inside the
 * network and no branches are taken.  Baseline x86-64 (scalar) code is
 * used; no SIMD instruction is required, which keeps this within the
 * allowed SSE2/AVX/AVX2 (no AVX-512) envelope.
 *
 * Register map while the network runs:
 *   r8 = x0  r9  = x1  r10 = x2  r11 = x3
 *   r12 = x4 r13 = x5  r14 = x6  r15 = x7    (%rax = scratch)
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

/*
 * CE_A lo, hi : ascending compare/exchange
 *   lo := min(lo,hi),  hi := max(lo,hi)   (signed 64-bit)
 */
.macro CE_A lo, hi
        movq    \lo, %rax
        cmpq    \hi, \lo            /* flags for \lo - \hi        */
        cmovg   \hi, \lo            /* \lo = min(\lo,\hi)         */
        cmovg   %rax, \hi           /* \hi = max(\lo,\hi)         */
.endm

/*
 * CE_D lo, hi : descending compare/exchange
 *   lo := max(lo,hi),  hi := min(lo,hi)   (signed 64-bit)
 */
.macro CE_D lo, hi
        movq    \lo, %rax
        cmpq    \hi, \lo            /* flags for \lo - \hi        */
        cmovl   \hi, \lo            /* \lo = max(\lo,\hi)         */
        cmovl   %rax, \hi           /* \hi = min(\lo,\hi)         */
.endm

/* void sort8(long n, long *a) */
sort8:
        shr     $3, %rdi            /* number of groups = n / 8   */
        je      .Ldone              /* defensive: n == 0          */

        /* save callee-saved registers used by the network */
        pushq   %r8
        pushq   %r9
        pushq   %r10
        pushq   %r11
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        .p2align 4
.Lgroup:
        /* ---- load the 8 elements of one group ---- */
        movq    0(%rsi),  %r8       /* x0 */
        movq    8(%rsi),  %r9       /* x1 */
        movq    16(%rsi), %r10      /* x2 */
        movq    24(%rsi), %r11      /* x3 */
        movq    32(%rsi), %r12      /* x4 */
        movq    40(%rsi), %r13      /* x5 */
        movq    48(%rsi), %r14      /* x6 */
        movq    56(%rsi), %r15      /* x7 */

        /* ------------------------------------------------------------
         * Bitonic sorting network for 8 elements (ascending).
         * ------------------------------------------------------------ */

        /* 1) two-element sorted runs:
         *    (0,1) asc, (2,3) desc, (4,5) desc, (6,7) asc */
        CE_A    %r8,  %r9
        CE_D    %r10, %r11
        CE_D    %r12, %r13
        CE_A    %r14, %r15

        /* 2) merge first half into ascending order: */
        CE_A    %r8,  %r10
        CE_A    %r9,  %r11
        CE_A    %r8,  %r9
        CE_A    %r10, %r11

        /* 3) merge second half into descending order: */
        CE_D    %r12, %r14
        CE_D    %r13, %r15
        CE_D    %r12, %r13
        CE_D    %r14, %r15

        /* 4) bitonic merge of [asc 0..3 | desc 4..7] to ascending: */
        CE_A    %r8,  %r12
        CE_A    %r9,  %r13
        CE_A    %r10, %r14
        CE_A    %r11, %r15

        CE_A    %r8,  %r10
        CE_A    %r9,  %r11
        CE_A    %r12, %r14
        CE_A    %r13, %r15

        CE_A    %r8,  %r9
        CE_A    %r10, %r11
        CE_A    %r12, %r13
        CE_A    %r14, %r15

        /* ---- store the sorted group back ---- */
        movq    %r8,  0(%rsi)
        movq    %r9,  8(%rsi)
        movq    %r10, 16(%rsi)
        movq    %r11, 24(%rsi)
        movq    %r12, 32(%rsi)
        movq    %r13, 40(%rsi)
        movq    %r14, 48(%rsi)
        movq    %r15, 56(%rsi)

        addq    $64, %rsi           /* advance to next group      */
        dec     %rdi
        jne     .Lgroup

        /* restore callee-saved registers */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %r11
        popq    %r10
        popq    %r9
        popq    %r8
.Ldone:
        ret

        .size   sort8, .-sort8
