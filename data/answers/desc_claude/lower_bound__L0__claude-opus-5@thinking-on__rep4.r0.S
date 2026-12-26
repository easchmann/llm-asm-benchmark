/* lower_bound: branchless binary search, 4 queries interleaved.
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Algorithm (per query), with a step count that depends only on n so that
 * several queries can share the same loop:
 *
 *   base = 0; len = n;                 // answer is in [base, base+len]
 *   while (len) {
 *       half = len >> 1;               // half < len, so base+half <= n-1
 *       if (sorted[base+half] < key)   // answer in [base+half+1, base+len]
 *           base += len - half;        // widened to [base+len-half, base+len]
 *       len = half;
 *   }
 *   return base;
 *
 * Both branches shrink len to half, so the length sequence (n, n/2, n/4, ...)
 * is key independent; the "less" case is a safe widening because
 * len <= 2*(len>>1) + 1.  base is kept as a pointer into sorted[].
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r9               /* r9 = remaining queries */
    testq   %r9, %r9
    jle     .Ldone

    .p2align 4
.Lgroup:
    cmpq    $4, %r9
    jb      .Ltail

    /* four independent search cursors, all starting at sorted[0] */
    movq    %rsi, %r12
    movq    %rsi, %r13
    movq    %rsi, %r14
    movq    %rsi, %r15
    movq    %rdi, %r10              /* len = n */

    .p2align 4
.Lin4:
    movq    %r10, %r11
    shrq    $1, %r11                /* half  = len >> 1       */
    movq    %r10, %rbx
    subq    %r11, %rbx              /* delta = len - half      */

    movq    (%r12,%r11,8), %rax     /* sorted[base0 + half]    */
    leaq    (%r12,%rbx,8), %rbp
    cmpq    (%rcx), %rax
    cmovl   %rbp, %r12

    movq    (%r13,%r11,8), %rax
    leaq    (%r13,%rbx,8), %rbp
    cmpq    8(%rcx), %rax
    cmovl   %rbp, %r13

    movq    (%r14,%r11,8), %rax
    leaq    (%r14,%rbx,8), %rbp
    cmpq    16(%rcx), %rax
    cmovl   %rbp, %r14

    movq    (%r15,%r11,8), %rax
    leaq    (%r15,%rbx,8), %rbp
    cmpq    24(%rcx), %rax
    cmovl   %rbp, %r15

    movq    %r11, %r10              /* len = half */
    testq   %r10, %r10
    jnz     .Lin4

    /* convert cursors back to indices and store */
    subq    %rsi, %r12
    subq    %rsi, %r13
    subq    %rsi, %r14
    subq    %rsi, %r15
    sarq    $3, %r12
    sarq    $3, %r13
    sarq    $3, %r14
    sarq    $3, %r15
    movq    %r12, (%r8)
    movq    %r13, 8(%r8)
    movq    %r14, 16(%r8)
    movq    %r15, 24(%r8)

    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %r9
    jmp     .Lgroup

    /* ---- remaining 1..3 queries, one at a time ---- */
    .p2align 4
.Ltail:
    testq   %r9, %r9
    jle     .Ldone

    .p2align 4
.Lone:
    movq    %rsi, %r12              /* base cursor */
    movq    %rdi, %r10              /* len = n     */
    movq    (%rcx), %rdx            /* key         */

    .p2align 4
.Lin1:
    movq    %r10, %r11
    shrq    $1, %r11                /* half  */
    movq    %r10, %rbx
    subq    %r11, %rbx              /* delta */
    movq    (%r12,%r11,8), %rax
    leaq    (%r12,%rbx,8), %rbp
    cmpq    %rdx, %rax
    cmovl   %rbp, %r12
    movq    %r11, %r10
    testq   %r10, %r10
    jnz     .Lin1

    subq    %rsi, %r12
    sarq    $3, %r12
    movq    %r12, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jnz     .Lone

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
