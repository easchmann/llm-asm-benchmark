/*
 * lower_bound: compute lower bound indices for multiple keys in a sorted array.
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each key in keys[0..q-1], find the first index i in sorted[0..n-1]
 * such that sorted[i] >= key, or n if no such element exists.
 * Results are stored in idx[0..q-1].
 */
.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers for safekeeping */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r12        /* r12 = sorted */
    movq    %rdx, %r13        /* r13 = q */
    movq    %rcx, %r14        /* r14 = keys */
    movq    %r8,  %r15        /* r15 = idx */

    /* Outer loop over all keys */
    xorq    %rdi, %rdi        /* rdi = key index (0) */

.outer_loop:
    cmpq    %rdi, %r13
    jge     .outer_done       /* if (rdi >= q) break */

    /* Load current key */
    movq    (%r14,%rdi,8), %rax   /* rax = keys[rdi] */

    /* Binary search for lower bound of rax in sorted[0..n-1] */
    xorq    %rsi, %rsi        /* rsi = low = 0 */
    movq    %rbx, %rdx        /* rdx = high = n */

.binary_loop:
    cmpq    %rsi, %rdx
    jge     .binary_done      /* if (low >= high) break */

    /* mid = (low + high) >> 1 */
    movq    %rsi, %rcx
    addq    %rdx, %rcx
    shrq    $1, %rcx          /* rcx = mid */

    /* Load sorted[mid] */
    movq    (%r12,%rcx,8), %r8    /* r8 = sorted[mid] */

    /* Conditional update: if sorted[mid] < key -> low = mid+1 else high = mid */
    leaq    1(%rcx), %r9      /* r9 = mid + 1 */
    cmpq    %rax, %r8
    cmovl   %r9, %rsi         /* if (sorted[mid] < key) low = mid+1 */
    cmovge  %rcx, %rdx        /* if (sorted[mid] >= key) high = mid */

    jmp     .binary_loop

.binary_done:
    /* Store result (low) into idx */
    movq    %rsi, (%r15,%rdi,8)

    /* Next key */
    incq    %rdi
    jmp     .outer_loop

.outer_done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
