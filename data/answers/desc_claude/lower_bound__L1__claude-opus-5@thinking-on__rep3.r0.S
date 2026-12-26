/* call-id: 798356 */
/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *                  rdi      rsi                rdx     rcx                r8
 *
 * idx[t] = smallest i in [0,n] with (i == n || sorted[i] >= keys[t])
 *
 * Branchless binary search, 4 queries interleaved.  Since n is shared by all
 * queries, the (len, half) control sequence is shared too; only the four
 * cursors differ.  That gives four independent load->cmp->cmov chains per
 * iteration, hiding L1 latency.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi                    /* [rsp] = n  (reloaded per block)  */

    cmpq    $4, %rdx
    jl      .Ltail_entry

/* ---------------- 4 queries at a time ---------------- */
    .p2align 4
.Lblock:
    movq    (%rcx), %r12            /* k0 */
    movq    8(%rcx), %r13           /* k1 */
    movq    16(%rcx), %r14          /* k2 */
    movq    24(%rcx), %r15          /* k3 */

    movq    %rsi, %r9               /* p0 = sorted */
    movq    %rsi, %r10              /* p1 */
    movq    %rsi, %r11              /* p2 */
    movq    %rsi, %rbx              /* p3 */

    movq    (%rsp), %rdi            /* len = n */
    cmpq    $1, %rdi
    jle     .Lblock_final

    .p2align 4
.Lblock_loop:
    movq    %rdi, %rbp
    shrq    $1, %rbp                /* half = len >> 1   (>= 1)        */
    subq    %rbp, %rdi              /* len -= half                     */
    decq    %rbp                    /* probe offset = half - 1         */

    leaq    8(%r9,%rbp,8), %rax     /* p0 + half*8                     */
    cmpq    (%r9,%rbp,8), %r12      /* k0 - p0[half-1]                 */
    cmovgq  %rax, %r9               /* advance if p0[half-1] < k0      */

    leaq    8(%r10,%rbp,8), %rax
    cmpq    (%r10,%rbp,8), %r13
    cmovgq  %rax, %r10

    leaq    8(%r11,%rbp,8), %rax
    cmpq    (%r11,%rbp,8), %r14
    cmovgq  %rax, %r11

    leaq    8(%rbx,%rbp,8), %rax
    cmpq    (%rbx,%rbp,8), %r15
    cmovgq  %rax, %rbx

    cmpq    $1, %rdi
    jg      .Lblock_loop

.Lblock_final:                      /* len == 1: answer = (p-base) + (*p < k) */
    xorl    %eax, %eax
    cmpq    (%r9), %r12
    setg    %al
    subq    %rsi, %r9
    sarq    $3, %r9
    addq    %rax, %r9
    movq    %r9, (%r8)

    xorl    %eax, %eax
    cmpq    (%r10), %r13
    setg    %al
    subq    %rsi, %r10
    sarq    $3, %r10
    addq    %rax, %r10
    movq    %r10, 8(%r8)

    xorl    %eax, %eax
    cmpq    (%r11), %r14
    setg    %al
    subq    %rsi, %r11
    sarq    $3, %r11
    addq    %rax, %r11
    movq    %r11, 16(%r8)

    xorl    %eax, %eax
    cmpq    (%rbx), %r15
    setg    %al
    subq    %rsi, %rbx
    sarq    $3, %rbx
    addq    %rax, %rbx
    movq    %rbx, 24(%r8)

    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdx
    cmpq    $4, %rdx
    jge     .Lblock

/* ---------------- leftover queries (0..3) ---------------- */
.Ltail_entry:
    testq   %rdx, %rdx
    jle     .Ldone

    .p2align 4
.Ltail_loop:
    movq    (%rcx), %r12            /* key */
    movq    %rsi, %r9               /* p = sorted */
    movq    (%rsp), %rdi            /* len = n */
    cmpq    $1, %rdi
    jle     .Ltail_final

    .p2align 4
.Ltail_in:
    movq    %rdi, %rbp
    shrq    $1, %rbp
    subq    %rbp, %rdi
    decq    %rbp
    leaq    8(%r9,%rbp,8), %rax
    cmpq    (%r9,%rbp,8), %r12
    cmovgq  %rax, %r9
    cmpq    $1, %rdi
    jg      .Ltail_in

.Ltail_final:
    xorl    %eax, %eax
    cmpq    (%r9), %r12
    setg    %al
    subq    %rsi, %r9
    sarq    $3, %r9
    addq    %rax, %r9
    movq    %r9, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Ltail_loop

.Ldone:
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
