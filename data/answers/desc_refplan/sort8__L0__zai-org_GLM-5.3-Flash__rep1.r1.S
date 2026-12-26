/* sort8: sorts n longs in blocks of 8 using a fixed 19-step sorting network. */
/* void sort8(long n, long *a)  -- n is a positive multiple of 8              */
/* GNU assembler, AT&T syntax, System V x86-64.                              */

    .text
    .globl sort8

/* Compare-exchange of two registers (signed 64-bit):
   if p > q then swap p and q, using %rbp as scratch.
   cmp q,p computes p - q; cmovg tests p > q (signed).
   cmov does not modify flags, so one comparison serves both moves. */
.macro CE p, q
    movq    %\p, %rbp
    cmpq    %\q, %\p
    cmovgq  %\q, %\p
    cmovgq  %rbp, %\q
.endm

sort8:
    pushq   %rbp
    pushq   %rbx

    movq    %rdi, %rax          /* save n briefly */
    shrq    $3, %rax            /* number of groups of 8 */
    testq   %rax, %rax
    jz      .Ldone

.Lloop:
    /* load group: elements 0..7 into rax rcx rdx r8 r9 r10 r11 rbx */
    movq    (%rsi),    %rax
    movq    8(%rsi),   %rcx
    movq    16(%rsi),  %rdx
    movq    24(%rsi),  %r8
    movq    32(%rsi),  %r9
    movq    40(%rsi),  %r10
    movq    48(%rsi),  %r11
    movq    56(%rsi),  %rbx

    /* sorting network, in order: */
    CE  rax, rcx                /* (0,1) */
    CE  rdx, r8                 /* (2,3) */
    CE  r9,  r10                /* (4,5) */
    CE  r11, rbx                /* (6,7) */
    CE  rax, rdx                /* (0,2) */
    CE  rcx, r8                 /* (1,3) */
    CE  r9,  r11                /* (4,6) */
    CE  r10, rbx                /* (5,7) */
    CE  rcx, rdx                /* (1,2) */
    CE  r10, r11                /* (5,6) */
    CE  rax, r9                 /* (0,4) */
    CE  r8,  rbx                /* (3,7) */
    CE  rcx, r10                /* (1,5) */
    CE  rdx, r11                /* (2,6) */
    CE  rcx, r9                 /* (1,4) */
    CE  r8,  r11                /* (3,6) */
    CE  rdx, r9                 /* (2,4) */
    CE  r8,  r10                /* (3,5) */
    CE  r8,  r9                 /* (3,4) */

    /* store group back */
    movq    %rax, (%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rax
    jnz     .Lloop

.Ldone:
    popq    %rbx
    popq    %rbp
    ret
