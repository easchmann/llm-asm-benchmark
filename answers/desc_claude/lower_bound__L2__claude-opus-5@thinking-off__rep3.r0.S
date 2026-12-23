    .text
    .globl lower_bound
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
 * For each key k, compute min { i in [0,n] : i == n or sorted[i] >= k }.
 *
 * Branchless "power-of-two step" binary search:
 *
 *   base = 0
 *   len  = n
 *   while (len > 0) {
 *       half = len >> 1;                    // len/2
 *       base += (sorted[base + half] < k) ? (len - half) : 0;
 *       len   = half;
 *   }
 *   result = base
 *
 * This is the standard partition-point loop; it performs
 * ceil(log2(n+1)) iterations and keeps the invariant that the answer
 * lies in [base, base+len].
 */

lower_bound:
    .cfi_startproc
    testq   %rdx, %rdx              /* q <= 0 -> nothing to do (q >= 1 per spec) */
    jle     .Ldone

    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset 3, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset 6, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset 12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset 13, -40

    testq   %rdi, %rdi              /* n <= 0 -> all results are 0 */
    jle     .Lzero_fill

    xorq    %r9, %r9                /* t = 0 : key index */

    .p2align 4
.Lkey_loop:
    movq    (%rcx,%r9,8), %r10      /* k = keys[t] */
    xorl    %eax, %eax              /* base = 0 */
    movq    %rdi, %r11              /* len  = n  */

    .p2align 4
.Lsearch:
    movq    %r11, %rbx
    shrq    $1, %rbx                /* half = len >> 1 (len > 0, so unsigned ok) */

    leaq    (%rax,%rbx), %rbp       /* mid = base + half */
    movq    %r11, %r12
    subq    %rbx, %r12              /* len - half */
    leaq    (%rax,%r12), %r13       /* candidate base = base + (len - half) */

    cmpq    %r10, (%rsi,%rbp,8)     /* sorted[mid] - k */
    cmovlq  %r13, %rax              /* if sorted[mid] < k : base = base+(len-half) */

    movq    %rbx, %r11              /* len = half */
    testq   %r11, %r11
    jne     .Lsearch

    movq    %rax, (%r8,%r9,8)       /* idx[t] = base */

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey_loop

    jmp     .Lepilogue

    .p2align 4
.Lzero_fill:
    xorl    %eax, %eax
    xorq    %r9, %r9
.Lzf_loop:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lzf_loop

.Lepilogue:
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbp
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
.Ldone:
    ret
    .cfi_endproc
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
