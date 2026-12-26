/* lower_bound.S - x86-64 implementation of lower_bound */
/* System V AMD64 ABI, GNU assembler (AT&T syntax) */

#include <linux/unistd.h>

.text
.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ---------------------------------------------------------- */
    pushq   %rbx            /* save n        */
    pushq   %rbp            /* save sorted   */
    pushq   %r12            /* save q        */
    pushq   %r13            /* save keys     */
    pushq   %r14            /* save idx      */
    pushq   %r15            /* save loop counter t */

    /* ------------------------------------------------------------
     * Copy incoming arguments to callee-saved registers
     * RDI=n, RSI=sorted, RDX=q, RCX=keys, R8=idx
     * ---------------------------------------------------------- */
    movq    %rdi, %rbx      /* RBX = n */
    movq    %rsi, %rbp      /* RBP = sorted */
    movq    %rdx, %r12      /* R12 = q */
    movq    %rcx, %r13      /* R13 = keys */
    movq    %r8,  %r14      /* R14 = idx */

    /* ------------------------------------------------------------
     * Outer loop over queries: t = 0 .. q-1 (R15)
     * ---------------------------------------------------------- */
    xorq    %r15, %r15      /* t = 0 */

.Louter_loop:
    cmpq    %r12, %r15      /* if t >= q */
    jae     .Lepilogue      /*   jump to epilogue */

    /* Load current key into RDI */
    movq    (%r13,%r15,8), %rdi   /* key = keys[t] */

    /* Binary search initialisation */
    xorq    %rax, %rax      /* low  = 0 */
    movq    %rbx, %rcx      /* high = n */

    /* --------------------------------------------------------
     * Branchless binary search: while (low < high)
     * ------------------------------------------------------ */
.Linner_loop:
    cmpq    %rcx, %rax      /* compare low, high */
    jae     .Linner_done    /* if low >= high, exit */

    /* mid = (low + high) >> 1 */
    leaq    (%rax,%rcx), %rdx   /* rdx = low + high */
    shrq    $1, %rdx            /* mid = (low+high)/2 */

    /* mid1 = mid + 1 */
    leaq    1(%rdx), %r9        /* r9 = mid + 1 */

    /* val = sorted[mid] */
    movq    (%rbp,%rdx,8), %rsi /* rsi = sorted[mid] */

    /* Compare val with key (signed, 64-bit) */
    cmpq    %rdi, %rsi          /* val - key */

    /* if val >= key: high = mid */
    cmovge  %rdx, %rcx          /* CMOVGE: SF==OF */

    /* if val <  key: low = mid + 1 */
    cmovl   %r9, %rax           /* CMOVL: SF!=OF */

    jmp     .Linner_loop

.Linner_done:
    /* Store result: idx[t] = low */
    movq    %rax, (%r14,%r15,8)

    /* Next query */
    incq    %r15
    jmp     .Louter_loop

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ---------------------------------------------------------- */
.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
