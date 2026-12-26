.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq %rdi, %rbp   /* n */
    movq %rsi, %r12   /* sorted */
    movq %rdx, %rbx   /* q (counter) */
    movq %rcx, %r13   /* keys */
    movq %r8,  %r14   /* idx */

    /* Outer loop over each key */
.Loop_q:
    testq %rbx, %rbx
    jz   .Done_q

    /* load current key into rax */
    movq (%r13), %rax

    /* Binary search lo=0, hi=n */
    xorl %r15d, %r15d          /* lo = 0 */
    movq %rbp, %r9             /* hi = n */

.Loop_bin:
    cmp %r9, %r15
    jge .Bin_done              /* lo >= hi, done */

    /* mid = lo + (hi-lo)/2 */
    movq %r9, %r10             /* r10 = hi */
    subq %r15, %r10            /* r10 = hi-lo */
    shrq %r10                  /* r10 = (hi-lo)/2 */
    addq %r15, %r10            /* r10 = mid */

    /* load sorted[mid] */
    movq (%r12,%r10,8), %r11

    /* compare sorted[mid] with key */
    cmpq %rax, %r11
    jl   .Sorted_less          /* if sorted[mid] < key */

    /* sorted[mid] >= key: hi = mid */
    movq %r10, %r9
    jmp .Loop_bin

.Sorted_less:
    /* sorted[mid] < key: lo = mid+1 */
    leaq 1(%r10), %r15
    jmp .Loop_bin

.Bin_done:
    /* store result (lo) into idx */
    movq %r15, (%r14)

    /* advance pointers, decrement q */
    addq $8, %r13
    addq $8, %r14
    decq %rbx
    jmp .Loop_q

.Done_q:
    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
