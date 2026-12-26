/*
 * void sort8(long n, long *a)
 *
 * System V AMD64:
 *   rdi = n   (positive multiple of 8)
 *   rsi = a   (pointer to n 64-bit signed elements, sorted in place)
 *
 * For each block of 8 longs, apply the 19-comparator sorting network
 * given by NET.  Each compare-exchange is done branch-free with
 * cmp + two cmovg instructions.
 *
 * Register allocation inside the loop:
 *   rsi = current block pointer p (advances by 64 bytes)
 *   rdi = end pointer (a + 8*n)
 *   rax = v0, rcx = v1, rdx = v2, r8  = v3
 *   r9  = v4, r10 = v5, r11 = v6, rbx = v7
 *   r12 = temporary for compare-exchange
 */

    .text
    .globl sort8
    .type  sort8, @function

/* Compare-exchange: after CE ra, rb we have ra = min(ra,rb), rb = max(ra,rb) */
.macro CE ra, rb
    movq   \ra, %r12        /* save old ra              */
    cmpq   \rb, \ra         /* flags from ra - rb       */
    cmovgq \rb, %rax_tmp_\ra /* (placeholder, replaced below) */
.endm

/* GNU-as macros cannot concatenate register names portably; expand manually. */
.macro CEX ra, rb
    movq   \ra, %r12
    cmpq   \rb, \ra
    cmovgq \rb, \ra
    cmovgq %r12, \rb
.endm

sort8:
    pushq  %rbx
    pushq  %r12

    leaq   (%rsi,%rdi,8), %rdi   /* rdi = end = a + 8*n */
                                   /* rsi = p = a         */

.Lblock:
    /* load the 8 elements of this block */
    movq    0(%rsi), %rax
    movq    8(%rsi), %rcx
    movq   16(%rsi), %rdx
    movq   24(%rsi), %r8
    movq   32(%rsi), %r9
    movq   40(%rsi), %r10
    movq   48(%rsi), %r11
    movq   56(%rsi), %rbx

    /* -------- sorting network (19 comparators) -------- */
    CEX %rax, %rcx        /* {0,1} */
    CEX %rdx, %r8         /* {2,3} */
    CEX %r9,  %r10        /* {4,5} */
    CEX %r11, %rbx        /* {6,7} */
    CEX %rax, %rdx        /* {0,2} */
    CEX %rcx, %r8         /* {1,3} */
    CEX %r9,  %r11        /* {4,6} */
    CEX %r10, %rbx        /* {5,7} */
    CEX %rcx, %rdx        /* {1,2} */
    CEX %r10, %r11        /* {5,6} */
    CEX %rax, %r9         /* {0,4} */
    CEX %r8,  %rbx        /* {3,7} */
    CEX %rcx, %r10        /* {1,5} */
    CEX %rdx, %r11        /* {2,6} */
    CEX %rcx, %r9         /* {1,4} */
    CEX %r8,  %r11        /* {3,6} */
    CEX %rdx, %r9         /* {2,4} */
    CEX %r8,  %r10        /* {3,5} */
    CEX %r8,  %r9         /* {3,4} */
    /* --------------------------------------------------- */

    /* store the sorted block back */
    movq   %rax,   0(%rsi)
    movq   %rcx,   8(%rsi)
    movq   %rdx,  16(%rsi)
    movq   %r8,   24(%rsi)
    movq   %r9,   32(%rsi)
    movq   %r10,  40(%rsi)
    movq   %r11,  48(%rsi)
    movq   %rbx,  56(%rsi)

    addq   $64, %rsi
    cmpq   %rdi, %rsi
    jne    .Lblock

    popq   %r12
    popq   %rbx
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
