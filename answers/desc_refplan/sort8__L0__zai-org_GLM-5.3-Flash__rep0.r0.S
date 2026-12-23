    .text
    .globl sort8
    .type sort8, @function

/* Registers (System V):
   rdi = n, rsi = a on entry.
   rdi becomes the group count (n >> 3); rsi points at the current
   group and advances 64 bytes per iteration.
   The 8 elements of a group live in:
     elem0 = %rax, elem1 = %rcx, elem2 = %rdx, elem3 = %r8,
     elem4 = %r9,  elem5 = %r10, elem6 = %r11, elem7 = %rbx
   %rbp is used as the compare-exchange temporary.
   %rbx and %rbp are callee-saved: pushed/popped around the body. */

/* CE p, q : branch-free signed compare-exchange of group elements p and q.
   tmp = p; flags compare p vs q (cmp q, p -> p - q);
   if p > q: p = q and q = tmp(old p).
   cmov does not modify flags, so one cmp serves both cmovs. */
.macro CE p, q
    movq  \p, %rbp
    cmpq  \q, \p
    cmovgq \q, \p
    cmovgq %rbp, \q
.endm

sort8:
    pushq %rbp
    pushq %rbx

    shrq $3, %rdi            /* number of groups = n / 8 */
    testq %rdi, %rdi
    je .Ldone

.Louter:
    /* load the 8 elements of the current group */
    movq 0(%rsi),  %rax
    movq 8(%rsi),  %rcx
    movq 16(%rsi), %rdx
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %rbx

    /* sorting network, 19 compare-exchange steps in order */
    CE %rax, %rcx            /* (0,1) */
    CE %rdx, %r8             /* (2,3) */
    CE %r9,  %r10            /* (4,5) */
    CE %r11, %rbx            /* (6,7) */
    CE %rax, %rdx            /* (0,2) */
    CE %rcx, %r8             /* (1,3) */
    CE %r9,  %r11            /* (4,6) */
    CE %r10, %rbx            /* (5,7) */
    CE %rcx, %rdx            /* (1,2) */
    CE %r10, %r11            /* (5,6) */
    CE %rax, %r9             /* (0,4) */
    CE %r8,  %rbx            /* (3,7) */
    CE %rcx, %r10            /* (1,5) */
    CE %rdx, %r11            /* (2,6) */
    CE %rcx, %r9             /* (1,4) */
    CE %r8,  %r11            /* (3,6) */
    CE %rdx, %r9             /* (2,4) */
    CE %r8,  %r10            /* (3,5) */
    CE %r8,  %r9             /* (3,4) */

    /* store the 8 sorted elements back */
    movq %rax, 0(%rsi)
    movq %rcx, 8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8,  24(%rsi)
    movq %r9,  32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %rbx, 56(%rsi)

    addq $64, %rsi           /* advance to the next group */
    decq %rdi
    jnz .Louter

.Ldone:
    popq %rbx
    popq %rbp
    ret

    .size sort8, .-sort8
