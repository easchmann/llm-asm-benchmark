/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 argument registers:
 *   n     -> %rdi
 *   sorted-> %rsi
 *   q     -> %rdx
 *   keys  -> %rcx
 *   idx   -> %r8
 *
 * For each of the q queries, a branchless binary search (values selected
 * with cmov instead of unpredictable data-dependent branches) finds the
 * first index i with sorted[i] >= keys[t] and stores it in idx[t].
 */

    .section .text
    .p2align 4
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    pushq %rbx                    /* callee-saved scratch for the key */

    testq %rdx, %rdx              /* q == 0 -> nothing to do (q >= 1 per spec) */
    je    .Ldone

.Louter:                          /* %rdx = number of queries left */
    movq  (%rcx), %rbx            /* key = keys[t] */
    addq  $8, %rcx                /* keys++ */
    xorl  %eax, %eax              /* lo = 0 */
    movq  %rdi, %r9               /* hi = n */
    testq %rdi, %rdi
    je    .Lstore                 /* n == 0 (excluded by spec): result is 0 */

.Linner:
    leaq  (%rax,%r9,1), %r10      /* lo + hi */
    shrq  $1, %r10                /* mid = (lo+hi)/2  ==  lo + (hi-lo)/2      */
                                  /* (lo+hi < 2^64 for every n, no overflow) */
    cmpq  %rbx, (%rsi,%r10,8)     /* flags <- sorted[mid] - key  (signed)    */
    leaq  1(%r10), %r11           /* mid + 1 */
    cmovlq %r11, %rax             /* sorted[mid] <  key : lo = mid + 1 */
    cmovgeq %r10, %r9             /* sorted[mid] >= key : hi = mid     */
    cmpq  %rax, %r9               /* lo == hi ? (loop invariant lo <= hi) */
    jne   .Linner

.Lstore:
    movq  %rax, (%r8)             /* idx[t] = lo */
    addq  $8, %r8                 /* idx++ */
    decq  %rdx
    jne   .Louter

.Ldone:
    popq  %rbx
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
