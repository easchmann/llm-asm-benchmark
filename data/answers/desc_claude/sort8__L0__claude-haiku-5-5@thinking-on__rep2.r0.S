/* void sort8(long n, long *a);
 * System V AMD64: rdi = n, rsi = a.
 *
 * Each group of 8 longs is sorted in place with the fixed 19-comparator
 * network. Compare-exchange is branchless: cmp + cmov (signed).
 *
 * Register map for the 8 lanes:
 *   v0=rax v1=rcx v2=rdx v3=r8 v4=r9 v5=r10 v6=r11 v7=rbx
 * r12 is the scratch register used by the compare-exchange macro.
 */

        .text

/* CE x, y : if (x > y) swap(x, y)   (signed 64-bit)
 *   mov  x -> tmp
 *   cmp  y, x        ; flags = x - y
 *   cmovg y, x       ; x = min
 *   cmovg tmp, y     ; y = max
 */
        .macro CE x, y
        movq    %\x, %r12
        cmpq    %\y, %\x
        cmovgq  %\y, %\x
        cmovgq  %r12, %\y
        .endm

        .globl  sort8
        .type   sort8, @function
sort8:
        pushq   %rbx
        pushq   %r12

        testq   %rdi, %rdi
        jle     .Ldone

.Lgroup:
        movq    (%rsi),   %rax
        movq    8(%rsi),  %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %r8
        movq    32(%rsi), %r9
        movq    40(%rsi), %r10
        movq    48(%rsi), %r11
        movq    56(%rsi), %rbx

        /* 19-comparator network from NET[][] */
        CE      rax, rcx        /* (0,1) */
        CE      rdx, r8         /* (2,3) */
        CE      r9,  r10        /* (4,5) */
        CE      r11, rbx        /* (6,7) */
        CE      rax, rdx        /* (0,2) */
        CE      rcx, r8         /* (1,3) */
        CE      r9,  r11        /* (4,6) */
        CE      r10, rbx        /* (5,7) */
        CE      rcx, rdx        /* (1,2) */
        CE      r10, r11        /* (5,6) */
        CE      rax, r9         /* (0,4) */
        CE      r8,  rbx        /* (3,7) */
        CE      rcx, r10        /* (1,5) */
        CE      rdx, r11        /* (2,6) */
        CE      rcx, r9         /* (1,4) */
        CE      r8,  r11        /* (3,6) */
        CE      rdx, r9         /* (2,4) */
        CE      r8,  r10        /* (3,5) */
        CE      r8,  r9         /* (3,4) */

        movq    %rax, (%rsi)
        movq    %rcx, 8(%rsi)
        movq    %rdx, 16(%rsi)
        movq    %r8,  24(%rsi)
        movq    %r9,  32(%rsi)
        movq    %r10, 40(%rsi)
        movq    %r11, 48(%rsi)
        movq    %rbx, 56(%rsi)

        addq    $64, %rsi
        subq    $8, %rdi
        jg      .Lgroup

.Ldone:
        popq    %r12
        popq    %rbx
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
