    .text
    .globl  sort8
    .type   sort8, @function

/*
 * void sort8(long n, long *a)
 *   rdi = n   (positive multiple of 8)
 *   rsi = a   (array of n signed 64-bit longs, sorted in place
 *              independently within each group of 8 elements)
 *
 * The 19-comparator sorting network from NET is fully unrolled; each
 * compare-exchange is branchless (cmp + two cmovs sharing one flag
 * result).  Register assignment for one group:
 *   v0=rcx  v1=rdx  v2=r8  v3=r9  v4=r10  v5=r11  v6=rbx  v7=rbp
 * rax is scratch; rdi becomes the end-of-array byte pointer (a + 8*n);
 * rsi is the running group pointer, advanced 64 bytes per iteration.
 */

/* Compare-exchange: leaves min in \lo, max in \hi (signed 64-bit).
 * cmov reads but does not modify flags, so both cmovs reuse the
 * single cmp's result.  rax must not collide with \lo or \hi.
 */
.macro CMPXCHG8 lo, hi
    mov    \lo, %rax          /* save original lo               */
    cmp    \hi, \lo           /* set flags for lo > hi (signed) */
    cmovg  \hi, \lo           /* lo = min(lo, hi)               */
    cmovg  %rax, \hi          /* hi = max(lo, hi)               */
.endm

sort8:
    push   %rbp
    push   %rbx

    lea    (%rsi,%rdi,8), %rdi    /* rdi = end = a + 8*n (bytes) */
    cmp    %rsi, %rdi
    jbe    .Ldone                 /* n == 0: nothing to do       */

.Lgroup:
    /* load one group of eight longs */
    mov    0(%rsi),  %rcx
    mov    8(%rsi),  %rdx
    mov    16(%rsi), %r8
    mov    24(%rsi), %r9
    mov    32(%rsi), %r10
    mov    40(%rsi), %r11
    mov    48(%rsi), %rbx
    mov    56(%rsi), %rbp

    /* the 19 comparators of NET, in original order */
    CMPXCHG8 %rcx, %rdx           /* {0,1} */
    CMPXCHG8 %r8,  %r9            /* {2,3} */
    CMPXCHG8 %r10, %r11           /* {4,5} */
    CMPXCHG8 %rbx, %rbp           /* {6,7} */
    CMPXCHG8 %rcx, %r8            /* {0,2} */
    CMPXCHG8 %rdx, %r9            /* {1,3} */
    CMPXCHG8 %r10, %rbx           /* {4,6} */
    CMPXCHG8 %r11, %rbp           /* {5,7} */
    CMPXCHG8 %rdx, %r8            /* {1,2} */
    CMPXCHG8 %r11, %rbx           /* {5,6} */
    CMPXCHG8 %rcx, %r10           /* {0,4} */
    CMPXCHG8 %r9,  %rbp           /* {3,7} */
    CMPXCHG8 %rdx, %r11           /* {1,5} */
    CMPXCHG8 %r8,  %rbx           /* {2,6} */
    CMPXCHG8 %rdx, %r10           /* {1,4} */
    CMPXCHG8 %r9,  %rbx           /* {3,6} */
    CMPXCHG8 %r8,  %r10           /* {2,4} */
    CMPXCHG8 %r9,  %r11           /* {3,5} */
    CMPXCHG8 %r9,  %r10           /* {3,4} */

    /* store the sorted group back */
    mov    %rcx, 0(%rsi)
    mov    %rdx, 8(%rsi)
    mov    %r8,  16(%rsi)
    mov    %r9,  24(%rsi)
    mov    %r10, 32(%rsi)
    mov    %r11, 40(%rsi)
    mov    %rbx, 48(%rsi)
    mov    %rbp, 56(%rsi)

    add    $64, %rsi              /* next group                  */
    cmp    %rsi, %rdi
    ja     .Lgroup                /* while end > cur             */

.Ldone:
    pop    %rbx
    pop    %rbp
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
