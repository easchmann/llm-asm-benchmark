.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    pushq   %rbx                    /* save callee-saved registers */
    pushq   %r12

    /* Save arguments in non-volatile registers */
    movq    %rdi, %r12              /* r12 = n (preserve for outer loop) */
    movq    %rdx, %r9               /* r9 = q */
    movq    %rcx, %r10              /* r10 = keys */
    movq    %r8,  %r11              /* r11 = idx */
    /* rsi = sorted (unchanged) */

    xorq    %r8, %r8                /* r8 = t = 0 */

.loop_t:
    cmpq    %r8, %r9
    jge     .done                   /* if t >= q, exit */

    /* Load key = keys[t] */
    movq    (%r10,%r8,8), %rcx      /* rcx = key */

    /* Binary search: lo in rdx, hi in rax */
    xorq    %rdx, %rdx              /* lo = 0 */
    movq    %r12, %rax              /* hi = n */

.loop_bin:
    cmpq    %rdx, %rax
    jge     .bin_done               /* if lo >= hi, done */

    /* mid = lo + (hi - lo) / 2 */
    movq    %rax, %rdi
    subq    %rdx, %rdi
    shrq    $1, %rdi
    addq    %rdx, %rdi              /* rdi = mid */

    /* Load sorted[mid] */
    movq    (%rsi,%rdi,8), %rbx     /* rbx = sorted[mid] */

    cmpq    %rcx, %rbx
    jl      .less                   /* if sorted[mid] < key */

    /* else hi = mid */
    movq    %rdi, %rax
    jmp     .loop_bin

.less:
    /* lo = mid + 1 */
    leaq    1(%rdi), %rdx
    jmp     .loop_bin

.bin_done:
    /* Store result idx[t] = lo */
    movq    %rdx, (%r11,%r8,8)

    incq    %r8                     /* t++ */
    jmp     .loop_t

.done:
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
