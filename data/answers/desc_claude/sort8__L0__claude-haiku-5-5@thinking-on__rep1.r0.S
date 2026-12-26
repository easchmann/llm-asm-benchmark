/* void sort8(long n, long *a)
 * Sorts each consecutive group of 8 longs in place using the fixed
 * 19-comparator network. Branch-free compare-exchange via cmov.
 *
 * Register use:
 *   rbx = current group pointer (callee-saved, preserved)
 *   r12 = end pointer           (callee-saved, preserved)
 *   rax, rcx, rdx, rsi, rdi, r8, r9, r10 = v[0..7]
 *   r11 = temporary for compare-exchange
 */

    .text

/* CE x, y : after this, x = min(x, y) and y = max(x, y) (signed) */
    .macro CE x, y
    mov     \x, %r11
    cmp     \y, \x          /* flags from x - y */
    cmovg   \y, \x          /* if x > y: x = y  (min) */
    cmovg   %r11, \y        /* if x > y: y = old x (max) */
    .endm

    .globl  sort8
    .type   sort8, @function
sort8:
    push    %rbx
    push    %r12

    mov     %rsi, %rbx                  /* rbx = a */
    lea     (%rsi,%rdi,8), %r12         /* r12 = a + n */
    cmp     %r12, %rbx
    jae     .Ldone

.Lgroup:
    mov     (%rbx),   %rax              /* v[0] */
    mov     8(%rbx),  %rcx              /* v[1] */
    mov     16(%rbx), %rdx              /* v[2] */
    mov     24(%rbx), %rsi              /* v[3] */
    mov     32(%rbx), %rdi              /* v[4] */
    mov     40(%rbx), %r8               /* v[5] */
    mov     48(%rbx), %r9               /* v[6] */
    mov     56(%rbx), %r10              /* v[7] */

    /* NET[0..18] */
    CE      %rax, %rcx                  /* {0,1} */
    CE      %rdx, %rsi                  /* {2,3} */
    CE      %rdi, %r8                   /* {4,5} */
    CE      %r9,  %r10                  /* {6,7} */
    CE      %rax, %rdx                  /* {0,2} */
    CE      %rcx, %rsi                  /* {1,3} */
    CE      %rdi, %r9                   /* {4,6} */
    CE      %r8,  %r10                  /* {5,7} */
    CE      %rcx, %rdx                  /* {1,2} */
    CE      %r8,  %r9                   /* {5,6} */
    CE      %rax, %rdi                  /* {0,4} */
    CE      %rsi, %r10                  /* {3,7} */
    CE      %rcx, %r8                   /* {1,5} */
    CE      %rdx, %r9                   /* {2,6} */
    CE      %rcx, %rdi                  /* {1,4} */
    CE      %rsi, %r9                   /* {3,6} */
    CE      %rdx, %rdi                  /* {2,4} */
    CE      %rsi, %r8                   /* {3,5} */
    CE      %rsi, %rdi                  /* {3,4} */

    mov     %rax, (%rbx)
    mov     %rcx, 8(%rbx)
    mov     %rdx, 16(%rbx)
    mov     %rsi, 24(%rbx)
    mov     %rdi, 32(%rbx)
    mov     %r8,  40(%rbx)
    mov     %r9,  48(%rbx)
    mov     %r10, 56(%rbx)

    add     $64, %rbx
    cmp     %r12, %rbx
    jb      .Lgroup

.Ldone:
    pop     %r12
    pop     %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
