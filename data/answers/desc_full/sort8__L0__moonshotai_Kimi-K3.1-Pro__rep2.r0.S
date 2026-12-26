    .text

    /* Compare-exchange two registers, using %r12 as temporary storage. */
    .macro COMP_SWAP a, b
    movq    \a, %r12
    cmpq    \b, \a
    cmovg   \b, \a
    cmovg   %r12, \b
    .endm

    .globl sort8
    .type sort8, @function
sort8:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %rbx          /* Current group of eight elements. */
    movq    %rdi, %r11
    shrq    $3, %r11            /* Number of groups; n is a positive multiple of 8. */

.Lsort8_group:
    movq     0(%rbx), %rax      /* v[0] */
    movq     8(%rbx), %rcx      /* v[1] */
    movq    16(%rbx), %rdx      /* v[2] */
    movq    24(%rbx), %rsi      /* v[3] */
    movq    32(%rbx), %rdi      /* v[4] */
    movq    40(%rbx), %r8       /* v[5] */
    movq    48(%rbx), %r9       /* v[6] */
    movq    56(%rbx), %r10      /* v[7] */

    COMP_SWAP %rax, %rcx        /* {0, 1} */
    COMP_SWAP %rdx, %rsi        /* {2, 3} */
    COMP_SWAP %rdi, %r8         /* {4, 5} */
    COMP_SWAP %r9,  %r10        /* {6, 7} */
    COMP_SWAP %rax, %rdx        /* {0, 2} */
    COMP_SWAP %rcx, %rsi        /* {1, 3} */
    COMP_SWAP %rdi, %r9         /* {4, 6} */
    COMP_SWAP %r8,  %r10        /* {5, 7} */
    COMP_SWAP %rcx, %rdx        /* {1, 2} */
    COMP_SWAP %r8,  %r9         /* {5, 6} */
    COMP_SWAP %rax, %rdi        /* {0, 4} */
    COMP_SWAP %rsi, %r10        /* {3, 7} */
    COMP_SWAP %rcx, %r8         /* {1, 5} */
    COMP_SWAP %rdx, %r9         /* {2, 6} */
    COMP_SWAP %rcx, %rdi        /* {1, 4} */
    COMP_SWAP %rsi, %r9         /* {3, 6} */
    COMP_SWAP %rdx, %rdi        /* {2, 4} */
    COMP_SWAP %rsi, %r8         /* {3, 5} */
    COMP_SWAP %rsi, %rdi        /* {3, 4} */

    movq    %rax,  0(%rbx)
    movq    %rcx,  8(%rbx)
    movq    %rdx, 16(%rbx)
    movq    %rsi, 24(%rbx)
    movq    %rdi, 32(%rbx)
    movq    %r8,  40(%rbx)
    movq    %r9,  48(%rbx)
    movq    %r10, 56(%rbx)

    addq    $64, %rbx
    decq    %r11
    jne     .Lsort8_group

    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
    .purgem COMP_SWAP

    .section .note.GNU-stack,"",@progbits
