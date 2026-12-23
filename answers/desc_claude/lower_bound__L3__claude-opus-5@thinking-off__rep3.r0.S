    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8  = idx
 *
 * For each key k, compute the number of elements of sorted that are < k,
 * i.e. the index of the first element >= k (or n).
 *
 * Branchless: maintain a base pointer and a remaining length; each step
 * halves the length and conditionally advances the base.
 *   half = len >> 1
 *   if (base[half] < key) base += half + 1, len -= half + 1
 *   else                  len = half
 * This is the classic partition-point loop; the number of iterations
 * depends only on n, so the inner loop count is key-independent but the
 * per-step branch is replaced by cmov.
 */
lower_bound:
    .cfi_startproc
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
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    testq   %rdx, %rdx
    jle     .Ldone                  /* q <= 0: nothing to do */
    testq   %rdi, %rdi
    jle     .Lzero_n                /* n <= 0: all results are 0 (== n) */

    xorl    %r9d, %r9d              /* r9 = query counter i = 0 */

    .p2align 4
.Lkey_loop:
    movq    (%rcx,%r9,8), %r10      /* r10 = key */
    movq    %rsi, %r11              /* r11 = base = sorted */
    movq    %rdi, %rbx              /* rbx  = len  = n */

    .p2align 4
.Lstep:
    movq    %rbx, %rbp
    shrq    $1, %rbp                /* rbp = half = len >> 1 */
    /* candidate "take upper half" values */
    leaq    8(%r11,%rbp,8), %r12    /* r12 = base + (half+1) elements */
    movq    %rbx, %r13
    subq    %rbp, %r13
    decq    %r13                    /* r13 = len - half - 1 */
    cmpq    %r10, (%r11,%rbp,8)     /* base[half] - key */
    cmovl   %r12, %r11              /* if base[half] < key: base = r12 */
    cmovl   %r13, %rbx              /* if base[half] < key: len  = r13 */
    cmovge  %rbp, %rbx              /* else:                len  = half */
    testq   %rbx, %rbx
    jg      .Lstep

    /* result index = (base - sorted) / 8 */
    subq    %rsi, %r11
    sarq    $3, %r11
    movq    %r11, (%r8,%r9,8)

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey_loop

.Ldone:
    popq    %r15
    .cfi_def_cfa_offset 48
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

/* n <= 0 (defensive): every answer is n, clamped to 0 */
.Lzero_n:
    xorl    %r9d, %r9d
    xorl    %eax, %eax
.Lzero_loop:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lzero_loop
    jmp     .Ldone
    .cfi_endproc
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
