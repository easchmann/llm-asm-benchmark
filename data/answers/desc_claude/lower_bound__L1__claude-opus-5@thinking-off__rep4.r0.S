/* call-id: 268411 */
/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Branchless binary search (cmov), two queries interleaved to hide the
 * load latency of the dependent probe chain.
 *
 * Invariant form:
 *   base = sorted; len = n
 *   while (len > 1) {
 *       half = len >> 1;            // 1 <= half < len
 *       len -= half;                // strictly decreases
 *       if (base[half-1] < key) base += half;
 *   }
 *   idx = (base - sorted) + (base[0] < key)
 *
 * Bounds: base+len <= sorted+n always holds, and half-1 < len, so every
 * probe base[half-1] and the final base[0] are in range (n >= 1).
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    .cfi_startproc

    testq   %rdx, %rdx
    jle     .Lret                   /* q <= 0: nothing to write            */
    testq   %rdi, %rdi
    jle     .Lzero_n                /* n <= 0: every answer is 0           */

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

    movq    %rsi, %r12              /* r12 = sorted  */
    movq    %rdi, %r13              /* r13 = n       */
    movq    %rcx, %r14              /* r14 = keys    */
    movq    %r8,  %r15              /* r15 = idx     */
    movq    %rdx, %rcx              /* rcx = q       */
    xorl    %r9d, %r9d              /* r9  = t = 0   */

    cmpq    $2, %rcx
    jb      .Lodd_tail              /* q == 1 -> single search             */

    movq    %rcx, %r10
    andq    $-2, %r10               /* r10 = q & ~1                        */

/* ===================== two interleaved searches ======================== */
    .p2align 4
.Lpair_loop:
    movq    (%r14,%r9,8),  %rax     /* keyA */
    movq    8(%r14,%r9,8), %rdx     /* keyB */

    movq    %r12, %rsi              /* baseA */
    movq    %r12, %rdi              /* baseB */
    movq    %r13, %rbx              /* lenA  */
    movq    %r13, %rbp              /* lenB  */

    .p2align 4
.Lpair_step:
    /* ---- step for A ---- */
    movq    %rbx, %r11
    shrq    $1, %r11                /* halfA */
    subq    %r11, %rbx              /* lenA -= halfA */
    leaq    (%rsi,%r11,8), %r8
    cmpq    %rax, -8(%r8)
    cmovl   %r8, %rsi

    /* ---- step for B ---- */
    movq    %rbp, %r11
    shrq    $1, %r11                /* halfB */
    subq    %r11, %rbp
    leaq    (%rdi,%r11,8), %r8
    cmpq    %rdx, -8(%r8)
    cmovl   %r8, %rdi

    cmpq    $1, %rbx                /* lenA and lenB shrink identically    */
    ja      .Lpair_step

    /* ---- finalize A ---- */
    subq    %r12, %rsi
    shrq    $3, %rsi
    xorl    %r8d, %r8d
    cmpq    %rax, (%r12,%rsi,8)
    setl    %r8b
    addq    %r8, %rsi
    movq    %rsi, (%r15,%r9,8)

    /* ---- finalize B ---- */
    subq    %r12, %rdi
    shrq    $3, %rdi
    xorl    %r8d, %r8d
    cmpq    %rdx, (%r12,%rdi,8)
    setl    %r8b
    addq    %r8, %rdi
    movq    %rdi, 8(%r15,%r9,8)

    addq    $2, %r9
    cmpq    %r10, %r9
    jb      .Lpair_loop

/* ===================== odd leftover query ============================== */
.Lodd_tail:
    cmpq    %rcx, %r9
    jae     .Lepilogue

    movq    (%r14,%r9,8), %rax      /* key  */
    movq    %r12, %rsi              /* base */
    movq    %r13, %rbx              /* len  */

    cmpq    $1, %rbx
    jbe     .Lsingle_fin
    .p2align 4
.Lsingle_step:
    movq    %rbx, %r11
    shrq    $1, %r11
    subq    %r11, %rbx
    leaq    (%rsi,%r11,8), %r8
    cmpq    %rax, -8(%r8)
    cmovl   %r8, %rsi
    cmpq    $1, %rbx
    ja      .Lsingle_step

.Lsingle_fin:
    subq    %r12, %rsi
    shrq    $3, %rsi
    xorl    %r8d, %r8d
    cmpq    %rax, (%r12,%rsi,8)
    setl    %r8b
    addq    %r8, %rsi
    movq    %rsi, (%r15,%r9,8)

.Lepilogue:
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
.Lret:
    ret

/* n <= 0 (defensive): write zeros into idx[0..q-1] */
.Lzero_n:
    xorl    %eax, %eax
.Lzero_loop:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     .Lzero_loop
    ret

    .cfi_endproc
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
