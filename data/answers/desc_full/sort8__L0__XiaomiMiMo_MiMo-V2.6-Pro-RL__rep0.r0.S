/*
 * void sort8(long n, long *a);
 *
 *   n : number of 64-bit elements (positive multiple of 8)
 *   a : array of n signed longs, sorted in place inside each block of 8
 *
 * Each block of 8 elements is sorted with the 19-comparator network
 *
 *   {0,1},{2,3},{4,5},{6,7},{0,2},{1,3},{4,6},{5,7},{1,2},{5,6},
 *   {0,4},{3,7},{1,5},{2,6},{1,4},{3,6},{2,4},{3,5},{3,4}
 *
 * exactly as in the reference C code (each comparator puts the smaller
 * value in the lower index and the larger value in the higher index).
 *
 * x86-64 System V ABI, GNU assembler (AT&T syntax), no function calls,
 * no AVX-512.
 *
 * Register allocation inside the loop body:
 *   v[0]=%r8  v[1]=%r9  v[2]=%r10  v[3]=%rax
 *   v[4]=%rcx v[5]=%rdx v[6]=%rsi  v[7]=%rdi
 *   scratch: %r11,  block pointer: %rbx,  end pointer: %r12
 */

        .text
        .globl  sort8
        .type   sort8, @function

/*
 * cxg LO, HI
 *   compare-exchange on signed 64-bit values:
 *       LO = min(LO, HI),  HI = max(LO, HI)
 *   uses %r11 as scratch, leaves flags of the comparison (they are not
 *   needed afterwards), does not touch any other register.
 */
        .macro  cxg lo, hi
        movq    \lo, %r11
        cmpq    \hi, \lo            /* \lo - \hi                       */
        cmovg   \hi, \lo            /* if \lo > \hi : \lo = \hi (min)  */
        cmovg   %r11, \hi           /*            : \hi = old \lo (max)*/
        .endm

sort8:
        pushq   %rbx
        pushq   %r12

        movq    %rsi, %rbx              /* rbx = &a[g] (current block) */
        leaq    (%rsi,%rdi,8), %r12     /* r12 = a + n                 */
        cmpq    %r12, %rbx
        jae     .Ldone                  /* handles n <= 0 as well      */

.Lgroup:
        /* ---- load the 8 elements of the current block ---- */
        movq    0(%rbx), %r8            /* v[0] */
        movq    8(%rbx), %r9            /* v[1] */
        movq   16(%rbx), %r10           /* v[2] */
        movq   24(%rbx), %rax           /* v[3] */
        movq   32(%rbx), %rcx           /* v[4] */
        movq   40(%rbx), %rdx           /* v[5] */
        movq   48(%rbx), %rsi           /* v[6] */
        movq   56(%rbx), %rdi           /* v[7] */

        /* ---- the 19 comparators of NET ---- */
        cxg     %r8,  %r9               /* {0,1} */
        cxg     %r10, %rax              /* {2,3} */
        cxg     %rcx, %rdx              /* {4,5} */
        cxg     %rsi, %rdi              /* {6,7} */
        cxg     %r8,  %r10              /* {0,2} */
        cxg     %r9,  %rax              /* {1,3} */
        cxg     %rcx, %rsi              /* {4,6} */
        cxg     %rdx, %rdi              /* {5,7} */
        cxg     %r9,  %r10              /* {1,2} */
        cxg     %rdx, %rsi              /* {5,6} */
        cxg     %r8,  %rcx              /* {0,4} */
        cxg     %rax, %rdi              /* {3,7} */
        cxg     %r9,  %rdx              /* {1,5} */
        cxg     %r10, %rsi              /* {2,6} */
        cxg     %r9,  %rcx              /* {1,4} */
        cxg     %rax, %rsi              /* {3,6} */
        cxg     %r10, %rcx              /* {2,4} */
        cxg     %rax, %rdx              /* {3,5} */
        cxg     %rax, %rcx              /* {3,4} */

        /* ---- store the sorted block back ---- */
        movq    %r8,   0(%rbx)          /* v[0] */
        movq    %r9,   8(%rbx)          /* v[1] */
        movq    %r10, 16(%rbx)          /* v[2] */
        movq    %rax, 24(%rbx)          /* v[3] */
        movq    %rcx, 32(%rbx)          /* v[4] */
        movq    %rdx, 40(%rbx)          /* v[5] */
        movq    %rsi, 48(%rbx)          /* v[6] */
        movq    %rdi, 56(%rbx)          /* v[7] */

        /* ---- next block ---- */
        addq    $64, %rbx
        cmpq    %r12, %rbx
        jb      .Lgroup

.Ldone:
        popq    %r12
        popq    %rbx
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
