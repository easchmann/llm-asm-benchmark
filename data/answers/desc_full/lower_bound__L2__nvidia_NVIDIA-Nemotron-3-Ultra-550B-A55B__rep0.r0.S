/* lower_bound implementation for x86-64 (AVX2 not required, but allowed).
 * Computes lower_bound for each key in parallel using scalar binary search.
 * System V AMD64 ABI, AT&T syntax, GNU assembler. */

.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers for safe keeping across loops */
    movq    %rdi, %rbx        /* n */
    movq    %rsi, %rbp        /* sorted */
    movq    %rdx, %r12        /* q */
    movq    %rcx, %r13        /* keys */
    movq    %r8,  %r14        /* idx */
    xorq    %r15, %r15        /* t = 0 */

.L_keys_loop:
    cmpq    %r15, %r12
    jge     .L_done           /* if t >= q, we are done */

    /* Load current key */
    movq    (%r13, %r15, 8), %r10   /* key = keys[t] */

    /* Binary search for this key */
    xorq    %rcx, %rcx            /* low = 0 */
    movq    %rbx, %rdx            /* high = n */

.L_search_loop:
    cmpq    %rcx, %rdx
    jge     .L_search_done        /* exit if low >= high */

    movq    %rcx, %rax
    addq    %rdx, %rax
    shrq    $1, %rax              /* mid = (low + high) / 2 */

    movq    (%rbp, %rax, 8), %rsi /* sorted[mid] */
    leaq    1(%rax), %r11         /* mid + 1 */

    cmpq    %r10, %rsi            /* sorted[mid] - key */
    cmovl   %r11, %rcx            /* if sorted[mid] < key: low = mid + 1 */
    cmovge  %rax, %rdx            /* else: high = mid */

    jmp     .L_search_loop

.L_search_done:
    movq    %rcx, (%r14, %r15, 8) /* idx[t] = low */
    incq    %r15
    jmp     .L_keys_loop

.L_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
