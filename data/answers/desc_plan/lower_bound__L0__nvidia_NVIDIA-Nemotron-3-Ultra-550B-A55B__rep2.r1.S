.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13

    /* Argument setup per System V AMD64 ABI:
       RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx */
    movq %rdi, %rbx      /* RBX = n (constant for all searches) */
    movq %rdx, %r13      /* R13 = q counter */
    /* RSI = sorted base (unchanged) */
    /* RCX = keys pointer (will advance) */
    /* R8  = idx pointer  (will advance) */

.Louter_loop:
    testq %r13, %r13
    jz .Ldone

    movq (%rcx), %r9     /* R9 = current key */
    addq $8, %rcx        /* advance keys pointer */

    /* Binary search initialization */
    xorq %rax, %rax      /* RAX = lo = 0 */
    movq %rbx, %r10      /* R10 = hi = n */

.Linner_loop:
    cmpq %r10, %rax      /* compare lo with hi */
    jge .Linner_done     /* if lo >= hi, exit inner loop */

    movq %r10, %r12
    subq %rax, %r12      /* R12 = hi - lo */
    shrq $1, %r12        /* R12 = (hi - lo) / 2 */
    addq %rax, %r12      /* R12 = mid = lo + (hi - lo)/2 */

    movq (%rsi, %r12, 8), %r11  /* R11 = sorted[mid] */
    cmpq %r9, %r11       /* compare sorted[mid] with key */
    jl .Lless_branch     /* if sorted[mid] < key, go to less_branch */

    /* else branch: hi = mid */
    movq %r12, %r10
    jmp .Linner_loop

.Lless_branch:
    /* lo = mid + 1 */
    leaq 1(%r12), %rax
    jmp .Linner_loop

.Linner_done:
    /* RAX holds final lo (lower bound index) */
    movq %rax, (%r8)     /* store result to idx[t] */
    addq $8, %r8         /* advance idx pointer */

    decq %r13
    jnz .Louter_loop

.Ldone:
    /* Epilogue: restore callee-saved registers */
    popq %r13
    popq %r12
    popq %rbx
    retq

.size lower_bound, .-lower_bound
