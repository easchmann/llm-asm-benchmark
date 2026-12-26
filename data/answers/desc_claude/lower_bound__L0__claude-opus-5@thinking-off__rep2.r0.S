/* lower_bound: branchless binary search over a sorted array of longs.
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * SysV argument registers:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Algorithm, per query key k ("power-of-two step" lower_bound):
 *
 *   p = 1 << floor(log2(n))                 // largest power of 2 <= n
 *   base = 0
 *   if (sorted[n - p] < k) base = n - p     // align: leaves p elements
 *   for (step = p >> 1; step != 0; step >>= 1)
 *       if (sorted[base + step] < k) base += step
 *   result = base + (sorted[base] < k)
 *
 * All touched indices lie in [0, n-1]: after alignment base is 0 or
 * n - p, and the remaining steps sum to p - 1, so the largest index is
 * at most (n - p) + (p - 1) = n - 1.
 *
 * The search contains no data-dependent branches (only cmov), so query
 * cost is independent of the key distribution.  The step loop is fully
 * unrolled via a jump into a chain of step blocks selected by
 * floor(log2(n)), so there is no loop counter either.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4

lower_bound:
    .cfi_startproc

    testq   %rdx, %rdx
    jle     .Lepilogue_bare             /* q <= 0: nothing to do */

    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48

    /* Stash pointers in callee-saved / stable registers:
     *   r12 = sorted
     *   r13 = keys
     *   r14 = idx
     *   rbx = q (remaining query count)
     */
    movq    %rsi, %r12
    movq    %rcx, %r13
    movq    %r8,  %r14
    movq    %rdx, %rbx

    testq   %rdi, %rdi
    jle     .Lall_zero                  /* n <= 0: every answer is 0 */

    /* rbp = p = 1 << floor(log2(n))  (largest power of two <= n) */
    bsrq    %rdi, %rcx                  /* n >= 1 => bsr defined */
    movl    $1, %ebp
    shlq    %cl, %rbp                   /* rbp = p */

    /* r11 = n - p  (index used by the alignment comparison) */
    movq    %rdi, %r11
    subq    %rbp, %r11

    /* r10 = p >> 1 = initial step */
    movq    %rbp, %r10
    shrq    $1, %r10

    .p2align 4
.Lquery:
    movq    (%r13), %r9                 /* r9 = key */

    /* --- alignment step: base = (sorted[n-p] < key) ? n-p : 0 --- */
    xorl    %eax, %eax                  /* base = 0 */
    cmpq    %r9, (%r12,%r11,8)          /* sorted[n-p] - key */
    cmovlq  %r11, %rax                  /* if sorted[n-p] < key: base = n-p */

    /* --- halving steps: step = p>>1, p>>2, ..., 1 --- */
    movq    %r10, %rsi                  /* rsi = step */
    testq   %rsi, %rsi
    je      .Lfinal                     /* p == 1 => no halving steps */

    .p2align 4
.Lstep:
    leaq    (%rax,%rsi), %rdx           /* probe = base + step */
    cmpq    %r9, (%r12,%rdx,8)          /* sorted[probe] - key */
    cmovlq  %rdx, %rax                  /* if less: base = probe */
    shrq    $1, %rsi
    jne     .Lstep

.Lfinal:
    /* result = base + (sorted[base] < key) */
    xorl    %edx, %edx
    cmpq    %r9, (%r12,%rax,8)
    setl    %dl
    addq    %rdx, %rax

    movq    %rax, (%r14)                /* idx[t] = result */

    addq    $8, %r13                    /* ++keys */
    addq    $8, %r14                    /* ++idx  */
    decq    %rbx
    jne     .Lquery

    jmp     .Lepilogue

    /* n <= 0: the while loop never executes, so every answer is 0.
     * (Spec guarantees n >= 1; handled for safety.) */
    .p2align 4
.Lall_zero:
    movq    $0, (%r14)
    addq    $8, %r14
    decq    %rbx
    jne     .Lall_zero

.Lepilogue:
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbp
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret

.Lepilogue_bare:
    ret

    .cfi_endproc
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
