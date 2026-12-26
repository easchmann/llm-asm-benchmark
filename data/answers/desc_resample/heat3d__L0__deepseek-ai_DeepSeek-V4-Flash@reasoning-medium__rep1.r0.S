    .section .rodata
    .align 8
.LC125:
    .double 0.125
.LC25:
    .double 0.25

    .text
    .globl heat3d
    .type heat3d, @function

/* Update macro:
   rdi = source array
   rsi = destination array
   rdx = n
   Clobbers many caller-saved and saved-but-not-needed registers.
*/
.macro UPDATE
    movq    %rdx, %r10
    leaq    0(,%r10,8), %r8          /* r8 = 8*n, j offset in bytes */
    movq    %r8, %rax
    imulq   %r10, %rax
    movq    %rax, %r9                /* r9 = 8*n*n, i offset in bytes */
    leaq    -2(%r10), %r11           /* number of interior points per dim */

    /* Move source/dest pointers to element (1,1,1). */
    addq    %r9, %rdi
    addq    %r9, %rsi
    addq    %r8, %rdi
    addq    %r8, %rsi
    addq    $8, %rdi
    addq    $8, %rsi

    movq    %rdi, %r14               /* current i-plane source base */
    movq    %rsi, %r15               /* current i-plane dest base */
    movq    %r11, %r12               /* i loop count */

1:
    movq    %r14, %rbx
    movq    %r15, %rbp
    movq    %r11, %r13               /* j loop count */

2:
    movq    %rbx, %rdi
    movq    %rbp, %rsi
    movq    %r11, %rcx               /* k loop count */

3:
    movsd   (%rdi), %xmm0            /* center */
    mulsd   .LC25(%rip), %xmm0

    /* k neighbors */
    movsd   8(%rdi), %xmm1
    addsd   -8(%rdi), %xmm1

    /* i neighbors */
    movq    %rdi, %rax
    subq    %r9, %rax
    movsd   (%rax), %xmm2
    addsd   (%rdi,%r9), %xmm2
    addsd   %xmm2, %xmm1

    /* j neighbors */
    movq    %rdi, %rax
    subq    %r8, %rax
    movsd   (%rax), %xmm2
    addsd   (%rdi,%r8), %xmm2
    addsd   %xmm2, %xmm1

    mulsd   .LC125(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     3b

    addq    %r8, %rbx
    addq    %r8, %rbp
    decq    %r13
    jnz     2b

    addq    %r9, %r14
    addq    %r9, %r15
    decq    %r12
    jnz     1b
.endm

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    %rdi, 0(%rsp)            /* tsteps */
    movq    %rsi, 8(%rsp)            /* n */
    movq    %rdx, 16(%rsp)           /* A */
    movq    %rcx, 24(%rsp)           /* B */

.Ltloop:
    /* A -> B */
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rsi
    movq    8(%rsp), %rdx
    UPDATE

    /* B -> A */
    movq    24(%rsp), %rdi
    movq    16(%rsp), %rsi
    movq    8(%rsp), %rdx
    UPDATE

    decq    0(%rsp)
    jne     .Ltloop

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
