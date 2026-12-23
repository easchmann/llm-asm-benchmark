.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Prologue: save callee-saved registers */
    pushq   %rbx            /* keys pointer */
    pushq   %r12            /* loop counter t */
    pushq   %r13            /* idx pointer */
    pushq   %r14            /* sorted pointer */
    pushq   %r15            /* n */

    /* System V AMD64 ABI arguments:
     * RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx */
    movq    %rdi, %r15      /* r15 = n */
    movq    %rsi, %r14      /* r14 = sorted */
    movq    %rdx, %r10      /* r10 = q (caller-saved) */
    movq    %rcx, %rbx      /* rbx = keys */
    movq    %r8,  %r13      /* r13 = idx */
    xorq    %r12, %r12      /* r12 = t = 0 */

.loop_t:
    cmpq    %r12, %r10      /* t vs q */
    jge     .done           /* if t >= q, exit */

    /* Load key = keys[t] */
    movq    (%rbx,%r12,8), %rax   /* rax = key */

    /* Binary search initialization */
    xorq    %rsi, %rsi            /* rsi = lo = 0 */
    movq    %r15, %rdx            /* rdx = hi = n */

.loop_bin:
    cmpq    %rsi, %rdx            /* lo vs hi */
    jge     .bin_done             /* if lo >= hi, done */

    /* mid = lo + (hi - lo) / 2 */
    movq    %rdx, %rcx
    subq    %rsi, %rcx            /* rcx = hi - lo */
    sarq    $1, %rcx              /* rcx = (hi - lo) / 2 (arithmetic shift) */
    addq    %rsi, %rcx            /* rcx = mid */

    /* Compare sorted[mid] with key */
    cmpq    %rax, (%r14,%rcx,8)   /* sets flags for sorted[mid] - key */

    /* if (sorted[mid] < key) lo = mid + 1; else hi = mid; */
    jl      .set_lo               /* signed less: sorted[mid] < key */
    /* else (sorted[mid] >= key) */
    movq    %rcx, %rdx            /* hi = mid */
    jmp     .loop_bin

.set_lo:
    leaq    1(%rcx), %rsi         /* lo = mid + 1 */
    jmp     .loop_bin

.bin_done:
    /* Store result idx[t] = lo */
    movq    %rsi, (%r13,%r12,8)

    incq    %r12                  /* t++ */
    jmp     .loop_t

.done:
    /* Epilogue: restore callee-saved registers in reverse order */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.size lower_bound, .-lower_bound
