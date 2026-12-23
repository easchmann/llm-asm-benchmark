/*
    void sort8(long n, long *a);

    Sorts a[0..n-1] in place (n is a positive multiple of 8) by applying
    a fixed 19-comparator sorting network to every group of 8 consecutive
    elements.

    System V AMD64, GNU assembler, AT&T syntax.
    No external calls.

    Stack frame: r12-r15 are callee-saved in the System V ABI, so they
    are pushed on entry and popped before returning.

    Register usage inside the loop:
        %rax : pointer to the current group (advances by 64 bytes)
        %rdi : one-past-the-end pointer (a + 8*n)
        %rdx : scratch register used by the compare-exchange
        %r8..%r15 : v0..v7, the eight elements of the current group
*/

    .text
    .globl sort8
    .type  sort8, @function

/*
    CE a, b : branchless compare-exchange of the values held in
    registers a and b.  After CE, reg a <= reg b (signed comparison).

        rdx = old a
        if (a > b) { a = old b; b = rdx(old a); }

    Implemented with cmov so it contains no data-dependent branches.
*/
.macro CE a, b
    movq   \a, %rdx                /* rdx = old a          */
    cmpq   \b, \a                  /* flags = a - b        */
    cmovg  \b, \a                  /* if a > b: a = old b  */
    cmovg  %rdx, \b                /* if a > b: b = old a  */
.endm

sort8:
    /* save callee-saved registers */
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    /* end = a + 8*n  (n counted in longs, 8 bytes each) */
    leaq   (%rsi,%rdi,8), %rdi
    movq   %rsi, %rax              /* group pointer = a */

    .p2align 4
.Lloop:
    /* ---- load the 8 elements of the group -------------------- */
    movq   0(%rax),  %r8           /* v0 */
    movq   8(%rax),  %r9           /* v1 */
    movq   16(%rax), %r10          /* v2 */
    movq   24(%rax), %r11          /* v3 */
    movq   32(%rax), %r12          /* v4 */
    movq   40(%rax), %r13          /* v5 */
    movq   48(%rax), %r14          /* v6 */
    movq   56(%rax), %r15          /* v7 */

    /* ---- the 19-comparator sorting network ------------------- */
    /* {0,1},{2,3},{4,5},{6,7} */
    CE     %r8,  %r9
    CE     %r10, %r11
    CE     %r12, %r13
    CE     %r14, %r15
    /* {0,2},{1,3},{4,6},{5,7} */
    CE     %r8,  %r10
    CE     %r9,  %r11
    CE     %r12, %r14
    CE     %r13, %r15
    /* {1,2},{5,6} */
    CE     %r9,  %r10
    CE     %r13, %r14
    /* {0,4},{3,7} */
    CE     %r8,  %r12
    CE     %r11, %r15
    /* {1,5},{2,6} */
    CE     %r9,  %r13
    CE     %r10, %r14
    /* {1,4},{3,6} */
    CE     %r9,  %r12
    CE     %r11, %r14
    /* {2,4},{3,5} */
    CE     %r10, %r12
    CE     %r11, %r13
    /* {3,4} */
    CE     %r11, %r12

    /* ---- store the sorted group back ------------------------- */
    movq   %r8,  0(%rax)
    movq   %r9,  8(%rax)
    movq   %r10, 16(%rax)
    movq   %r11, 24(%rax)
    movq   %r12, 32(%rax)
    movq   %r13, 40(%rax)
    movq   %r14, 48(%rax)
    movq   %r15, 56(%rax)

    /* ---- next group ------------------------------------------ */
    addq   $64, %rax
    cmpq   %rax, %rdi              /* while (ptr != end) */
    jne    .Lloop

    /* restore callee-saved registers */
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12

    ret

.Lend:
    .size sort8, .Lend - sort8
