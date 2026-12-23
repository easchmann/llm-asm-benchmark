.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* sorted base */
    movq    %rcx, %r14          /* keys pointer */
    movq    %r8,  %r15          /* idx pointer */
    /* q is already in %rdx, use as loop counter */

    /* Outer loop over q queries */
    testq   %rdx, %rdx
    jz      .done               /* q >= 1 per spec, but safe */

.outer_loop:
    movq    (%r14), %r10        /* load current key */

    /* Binary search: find lower bound of key in sorted[0..n-1] */
    xorq    %rbx, %rbx          /* low = 0 */
    movq    %r12, %rbp          /* high = n */
    jmp     .bs_check

.bs_loop:
    movq    %rbx, %r11
    addq    %rbp, %r11
    shrq    $1, %r11            /* mid = (low + high) >> 1 */

    movq    (%r13,%r11,8), %rax /* val = sorted[mid] */

    cmpq    %r10, %rax          /* compare val with key */
    jl      .bs_less            /* if val < key: low = mid + 1 */

    /* else val >= key: high = mid */
    movq    %r11, %rbp
    jmp     .bs_check

.bs_less:
    leaq    1(%r11), %rbx       /* low = mid + 1 */

.bs_check:
    cmpq    %rbp, %rbx
    jl      .bs_loop            /* while low < high */

    /* Store result */
    movq    %rbx, (%r15)

    /* Advance pointers */
    addq    $8, %r14
    addq    $8, %r15

    /* Decrement counter and loop */
    decq    %rdx
    jnz     .outer_loop

.done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
