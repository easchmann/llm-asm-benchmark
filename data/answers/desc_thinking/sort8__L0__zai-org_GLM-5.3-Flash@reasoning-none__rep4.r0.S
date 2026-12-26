/*
 * sort8.S — void sort8(long n, long *a)
 *
 * Sorts each aligned-in-array group of 8 consecutive longs in place using
 * the fixed 19-compare-exchange sorting network NET[19][2]:
 *
 *   for (g = 0; g < n; g += 8) {
 *       for (c = 0; c < 19; c++)
 *           if (v[NET[c][0]] > v[NET[c][1]]) swap them;
 *   }
 *
 * Per group, the 8 values are held in registers (v0..v7) and the 19
 * compare-exchanges are applied branchlessly with conditional moves:
 *
 *   CEX xa, xb :  t = xa; if (xa > xb) { xa = xb; xb = t; }
 *
 * leaving xa = min, xb = max (ascending), matching the C semantics where
 * v[i] gets the smaller and v[j] the larger value.
 *
 * Register map for one group:
 *   v0=%rbx v1=%rbp v2=%r12 v3=%r13 v4=%r14 v5=%r15 v6=%rcx v7=%rdx
 *   temp=%rsi   group pointer=%rax   end pointer=%rdi
 *
 * GNU assembler, AT&T syntax, System V AMD64. No external calls.
 */

    .text
    .p2align 4
    .globl sort8
    .type sort8, @function

/* Branchless compare-exchange: ascending order between the two named
   registers. Clobbers %rsi (temp). */
.macro CEX xa, xb
    movq    \xa, %rsi          /* t = xa                 */
    cmpq    \xb, \xa           /* flags: xa - xb         */
    cmovg   \xb, \xa           /* if xa > xb: xa = xb    */
    cmovg   %rsi, \xb          /* if xa > xb: xb = t (old xa) */
.endm

sort8:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* entry: %rdi = n, %rsi = a */
    leaq    (%rsi,%rdi,8), %rdi    /* end = a + 8*n */
    movq    %rsi, %rax             /* p = a */

.Lgroup:
    cmpq    %rdi, %rax
    jae     .Ldone

    /* load v[0..7] = p[0..7] */
    movq    (%rax),  %rbx
    movq    8(%rax), %rbp
    movq    16(%rax), %r12
    movq    24(%rax), %r13
    movq    32(%rax), %r14
    movq    40(%rax), %r15
    movq    48(%rax), %rcx
    movq    56(%rax), %rdx

    /* the 19 compare-exchanges, exactly in NET order */
    CEX %rbx, %rbp      /* (0,1) */
    CEX %r12, %r13      /* (2,3) */
    CEX %r14, %r15      /* (4,5) */
    CEX %rcx, %rdx      /* (6,7) */
    CEX %rbx, %r12      /* (0,2) */
    CEX %rbp, %r13      /* (1,3) */
    CEX %r14, %rcx      /* (4,6) */
    CEX %r15, %rdx      /* (5,7) */
    CEX %rbp, %r12      /* (1,2) */
    CEX %r15, %rcx      /* (5,6) */
    CEX %rbx, %r14      /* (0,4) */
    CEX %r13, %rdx      /* (3,7) */
    CEX %rbp, %r15      /* (1,5) */
    CEX %r12, %rcx      /* (2,6) */
    CEX %rbp, %r14      /* (1,4) */
    CEX %r13, %rcx      /* (3,6) */
    CEX %r12, %r14      /* (2,4) */
    CEX %r13, %r15      /* (3,5) */
    CEX %r13, %r14      /* (3,4) */

    /* store the sorted group back */
    movq    %rbx, (%rax)
    movq    %rbp, 8(%rax)
    movq    %r12, 16(%rax)
    movq    %r13, 24(%rax)
    movq    %r14, 32(%rax)
    movq    %r15, 40(%rax)
    movq    %rcx, 48(%rax)
    movq    %rdx, 56(%rax)

    addq    $64, %rax
    jmp     .Lgroup

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size sort8, .-sort8
