    .text

/*
 * Comparator (compare-exchange) for a register pair.
 *
 *   CMPXCHG L, H
 *
 * Ensures L = min(L,H), H = max(L,H) as signed 64-bit values:
 *
 *   r11 <- L            (save original L)
 *   cmpq H, L           (flags = L - H)
 *   cmovg H, L          (if L > H: L <- H      = min)
 *   cmovg r11, H        (if L > H: H <- old L  = max)
 *
 * cmov does not modify flags, so both cmovs use the same condition.
 */
.macro CMPXCHG lo, hi
    movq    \lo, %r11
    cmpq    \hi, \lo
    cmovg   \hi, \lo
    cmovg   %r11, \hi
.endm

/*
 * void sort8(long n, long *a)
 *
 *   %rdi = n   (positive multiple of 8)
 *   %rsi = a   (sorted in place, in blocks of 8 longs)
 *
 * Register map for one 8-long block:
 *   v[0]=%rax  v[1]=%rcx  v[2]=%rdx  v[3]=%rbx
 *   v[4]=%r8   v[5]=%r9   v[6]=%r10  v[7]=%rbp
 *   %r11 = comparator temporary
 *   %rdi = end pointer (a + 8*n), %rsi = block cursor
 */
    .p2align 4
    .globl  sort8
    .type   sort8, @function
sort8:
    pushq   %rbx
    pushq   %rbp

    leaq    (%rsi,%rdi,8), %rdi     /* end = a + 8*n (bytes) */
    cmpq    %rsi, %rdi
    je      .Ldone                  /* n == 0: outside contract, just return */

    .p2align 4
.Lblock:
    /* load the 8 longs of the current block */
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %rbx
    movq    32(%rsi), %r8
    movq    40(%rsi), %r9
    movq    48(%rsi), %r10
    movq    56(%rsi), %rbp

    /* 19-comparator sorting network (NET, fully unrolled) */
    CMPXCHG %rax, %rcx              /* {0,1} */
    CMPXCHG %rdx, %rbx              /* {2,3} */
    CMPXCHG %r8,  %r9               /* {4,5} */
    CMPXCHG %r10, %rbp              /* {6,7} */
    CMPXCHG %rax, %rdx              /* {0,2} */
    CMPXCHG %rcx, %rbx              /* {1,3} */
    CMPXCHG %r8,  %r10              /* {4,6} */
    CMPXCHG %r9,  %rbp              /* {5,7} */
    CMPXCHG %rcx, %rdx              /* {1,2} */
    CMPXCHG %r9,  %r10              /* {5,6} */
    CMPXCHG %rax, %r8               /* {0,4} */
    CMPXCHG %rbx, %rbp              /* {3,7} */
    CMPXCHG %rcx, %r9               /* {1,5} */
    CMPXCHG %rdx, %r10              /* {2,6} */
    CMPXCHG %rcx, %r8               /* {1,4} */
    CMPXCHG %rbx, %r10              /* {3,6} */
    CMPXCHG %rdx, %r8               /* {2,4} */
    CMPXCHG %rbx, %r9               /* {3,5} */
    CMPXCHG %rbx, %r8               /* {3,4} */

    /* store the sorted block back */
    movq    %rax,   0(%rsi)
    movq    %rcx,   8(%rsi)
    movq    %rdx,  16(%rsi)
    movq    %rbx,  24(%rsi)
    movq    %r8,   32(%rsi)
    movq    %r9,   40(%rsi)
    movq    %r10,  48(%rsi)
    movq    %rbp,  56(%rsi)

    addq    $64, %rsi               /* next block of 8 longs */
    cmpq    %rsi, %rdi
    jne     .Lblock

.Ldone:
    popq    %rbp
    popq    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
