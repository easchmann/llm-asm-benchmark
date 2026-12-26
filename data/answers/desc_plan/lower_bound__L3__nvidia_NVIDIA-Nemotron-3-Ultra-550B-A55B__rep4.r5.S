.section .text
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

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx          /* n */
    movq    %rsi, %r12          /* sorted */
    movq    %rdx, %r13          /* q */
    movq    %rcx, %r14          /* keys */
    movq    %r8,  %r15          /* idx */

    /* Loop over all keys */
    testq   %r13, %r13
    jz      .Lend

.Louter_loop:
    /* Load key */
    movq    (%r14), %rdi        /* key */

    /* Binary search: low = 0, high = n */
    movq    $0, %rsi            /* low */
    movq    %rbx, %rdx          /* high = n */

.Linner_loop:
    /* while (low < high) */
    cmpq    %rsi, %rdx
    jle     .Lfound             /* if low >= high, exit */

    /* mid = (low + high) >> 1 */
    movq    %rsi, %rax
    addq    %rdx, %rax
    shrq    $1, %rax            /* mid */

    /* Load sorted[mid] */
    movq    (%r12,%rax,8), %rcx /* sorted[mid] */

    /* Compare key with sorted[mid] */
    cmpq    %rdi, %rcx          /* key - sorted[mid] */
    jl      .Llow_update        /* if key > sorted[mid] (i.e., sorted[mid] < key) */

    /* sorted[mid] >= key: high = mid */
    movq    %rax, %rdx
    jmp     .Linner_loop

.Llow_update:
    /* sorted[mid] < key: low = mid + 1 */
    leaq    1(%rax), %rsi
    jmp     .Linner_loop

.Lfound:
    /* Store result (low) */
    movq    %rsi, (%r15)

    /* Advance to next key */
    addq    $8, %r14
    addq    $8, %r15
    decq    %r13
    jnz     .Louter_loop

.Lend:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
