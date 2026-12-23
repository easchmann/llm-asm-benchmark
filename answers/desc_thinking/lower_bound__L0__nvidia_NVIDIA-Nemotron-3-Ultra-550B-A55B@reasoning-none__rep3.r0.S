    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* Arguments (System V AMD64 ABI):
     * RDI = n          (size of sorted array)
     * RSI = sorted     (pointer to sorted array)
     * RDX = q          (number of queries)
     * RCX = keys       (pointer to keys array)
     * R8  = idx        (pointer to output idx array)
     */

    /* Prologue: save callee-saved registers we will use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Setup registers for the main loop */
    movq    %rdi, %r9       /* r9 = n (saved for inner loop) */
    movq    %rdx, %r10      /* r10 = q */
    movq    %rsi, %r11      /* r11 = sorted (base pointer) */
    movq    %rcx, %r12      /* r12 = keys (base pointer) */
    movq    %r8,  %r13      /* r13 = idx (base pointer) */

    /* Outer loop over queries */
    xorl    %r14d, %r14d    /* r14 = loop counter t = 0 */

.L_outer_loop:
    cmpq    %r10, %r14
    jae     .L_done         /* if t >= q, finish */

    /* Load current key */
    movq    (%r12, %r14, 8), %r15   /* r15 = keys[t] */

    /* Binary search initialization */
    xorl    %eax, %eax      /* lo = 0 (rax) */
    movq    %r9, %rcx       /* hi = n (rcx) */

.L_binary_search:
    cmpq    %rcx, %rax
    jae     .L_found        /* if lo >= hi, exit loop */

    /* mid = lo + (hi - lo) / 2 */
    movq    %rcx, %rdx
    subq    %rax, %rdx
    shrq    %rdx
    leaq    (%rax, %rdx), %rbx   /* rbx = mid */

    /* Load sorted[mid] */
    movq    (%r11, %rbx, 8), %rsi

    /* Compare sorted[mid] with key */
    cmpq    %r15, %rsi
    jl      .L_less         /* if sorted[mid] < key */

    /* else: hi = mid */
    movq    %rbx, %rcx
    jmp     .L_binary_search

.L_less:
    /* lo = mid + 1 */
    leaq    1(%rbx), %rax
    jmp     .L_binary_search

.L_found:
    /* Store result: idx[t] = lo (which is in rax) */
    movq    %rax, (%r13, %r14, 8)

    /* Next query */
    incq    %r14
    jmp     .L_outer_loop

.L_done:
    /* Epilogue: restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lower_bound, . - lower_bound
