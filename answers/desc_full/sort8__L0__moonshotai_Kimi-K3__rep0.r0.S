    .text

    .macro CMPXCHG_SIGNED lo, hi
    movq    \lo, %r11
    cmpq    \hi, \lo
    cmovg   \hi, \lo
    cmovg   %r11, \hi
    .endm

    .p2align 4
    .globl sort8
    .type sort8, @function
sort8:
    pushq   %rbx
    pushq   %rbp

    testq   %rdi, %rdi
    jle     .Ldone

    leaq    (%rsi,%rdi,8), %rbx    /* end of array */
    movq    %rsi, %rbp             /* current 8-element block */

    .p2align 4
.Lblock:
    /* rax=v[0], rcx=v[1], rdx=v[2], rsi=v[3],
       rdi=v[4], r8=v[5], r9=v[6], r10=v[7] */
    movq      0(%rbp), %rax
    movq      8(%rbp), %rcx
    movq     16(%rbp), %rdx
    movq     24(%rbp), %rsi
    movq     32(%rbp), %rdi
    movq     40(%rbp), %r8
    movq     48(%rbp), %r9
    movq     56(%rbp), %r10

    CMPXCHG_SIGNED %rax, %rcx      /* 0, 1 */
    CMPXCHG_SIGNED %rdx, %rsi      /* 2, 3 */
    CMPXCHG_SIGNED %rdi, %r8       /* 4, 5 */
    CMPXCHG_SIGNED %r9,  %r10      /* 6, 7 */

    CMPXCHG_SIGNED %rax, %rdx      /* 0, 2 */
    CMPXCHG_SIGNED %rcx, %rsi      /* 1, 3 */
    CMPXCHG_SIGNED %rdi, %r9       /* 4, 6 */
    CMPXCHG_SIGNED %r8,  %r10      /* 5, 7 */

    CMPXCHG_SIGNED %rcx, %rdx      /* 1, 2 */
    CMPXCHG_SIGNED %r8,  %r9       /* 5, 6 */

    CMPXCHG_SIGNED %rax, %rdi      /* 0, 4 */
    CMPXCHG_SIGNED %rsi, %r10      /* 3, 7 */

    CMPXCHG_SIGNED %rcx, %r8       /* 1, 5 */
    CMPXCHG_SIGNED %rdx, %r9       /* 2, 6 */

    CMPXCHG_SIGNED %rcx, %rdi      /* 1, 4 */
    CMPXCHG_SIGNED %rsi, %r9       /* 3, 6 */

    CMPXCHG_SIGNED %rdx, %rdi      /* 2, 4 */
    CMPXCHG_SIGNED %rsi, %r8       /* 3, 5 */

    CMPXCHG_SIGNED %rsi, %rdi      /* 3, 4 */

    movq    %rax,   0(%rbp)
    movq    %rcx,   8(%rbp)
    movq    %rdx,  16(%rbp)
    movq    %rsi,  24(%rbp)
    movq    %rdi,  32(%rbp)
    movq    %r8,   40(%rbp)
    movq    %r9,   48(%rbp)
    movq    %r10,  56(%rbp)

    addq    $64, %rbp
    cmpq    %rbx, %rbp
    jne     .Lblock

.Ldone:
    popq    %rbp
    popq    %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
