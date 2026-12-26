/* lower_bound.s - x86-64 implementation of lower_bound
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each key in keys[0..q-1], compute the smallest index i in [0, n]
 * such that sorted[i] >= key (or i = n if all elements are smaller).
 * Results are stored in idx[0..q-1].
 *
 * Uses a branchless binary search per key with AVX2-compatible instructions.
 */

.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    pushq   %rbx                    # save callee-saved register

    movq    %rdi, %r9               # r9 = n
    movq    %rsi, %r10              # r10 = sorted
    # rdx = q (loop counter)
    # rcx = keys pointer
    # r8  = idx pointer

    testq   %rdx, %rdx
    jz      .Ldone                  # q >= 1 per spec, but handle gracefully

.Louter_loop:
    movq    (%rcx), %rbx            # load current key into rbx
    xorq    %rdi, %rdi              # low = 0
    movq    %r9, %rsi               # high = n

    # Binary search: find first index where sorted[i] >= key
.Lsearch_loop:
    movq    %rdi, %rax
    addq    %rsi, %rax
    shrq    %rax                    # mid = (low + high) / 2
    movq    (%r10,%rax,8), %r11     # r11 = sorted[mid]
    cmpq    %rbx, %r11              # compare sorted[mid] with key
    leaq    1(%rax), %r11           # r11 = mid + 1
    cmovl   %r11, %rdi              # if sorted[mid] < key: low = mid + 1
    cmovge  %rax, %rsi              # else: high = mid
    cmpq    %rsi, %rdi              # compare high and low
    jl      .Lsearch_loop           # while low < high

    movq    %rdi, (%r8)             # store result (low)
    addq    $8, %rcx                # advance keys pointer
    addq    $8, %r8                 # advance idx pointer
    decq    %rdx
    jnz     .Louter_loop

.Ldone:
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
