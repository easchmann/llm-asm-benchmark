/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64: %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx
 *
 * Method: for each key k we compute
 *
 *      idx = |{ i : 0 <= i < n, sorted[i] < k }|
 *
 * (for a non-decreasing array this is exactly the lower bound index).
 * This count is found with binary lifting over the bits of
 * p = 1 << floor(log2(n)):
 *
 *      pos = 0;
 *      for (s = p; s; s >>= 1)
 *          if (sorted[min(pos + s - 1, n-1)] < k) pos += s;
 *      idx = min(pos, n);
 *
 * The invariant maintained is: sorted[i] < k for all i < pos.
 * Therefore the answer equals the largest reachable pos, which the greedy
 * bit walk finds exactly.  The load index is clamped to n-1, so no load is
 * ever out of bounds; clamping only ever loses precision when every
 * element is < k (in which case the final min(pos, n) yields n).
 *
 * The inner search is a fixed trip-count, fully branchless loop (cmov only).
 * Four keys are handled simultaneously so that several independent load
 * chains run in parallel and memory level parallelism is exposed.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        /* r10 = n - 1  (clamp value for load indices) */
        leaq    -1(%rdi), %r10

        /* p = 1 << floor(log2(n))  (n >= 1), kept on the stack */
        movq    %rcx, %r11              /* save keys */
        bsrq    %rdi, %rcx              /* rcx = floor(log2(n)) */
        movq    $1, %r9
        shlq    %cl, %r9                /* r9 = p */
        movq    %r9, (%rsp)
        movq    %r11, %rcx

        cmpq    $4, %rdx
        jb      .Lsingle

        .p2align 4
.Lblocks:
        movq    (%rcx),  %r14           /* keys[0] */
        movq    8(%rcx),  %r15          /* keys[1] */
        movq    16(%rcx), %rdi          /* keys[2] */
        movq    24(%rcx), %r11          /* keys[3] */

        xorl    %ebx,   %ebx            /* pos0 = 0 */
        xorl    %ebp,   %ebp            /* pos1 = 0 */
        xorl    %r12d,  %r12d           /* pos2 = 0 */
        xorl    %r13d,  %r13d           /* pos3 = 0 */
        movq    (%rsp), %r9             /* s = p */

        .p2align 4
.Lstep:
        /* ---------------- lane 0 : pos %rbx, key %r14 ---------------- */
        leaq    -1(%rbx,%r9), %rax      /* index = pos + s - 1 */
        cmpq    %r10, %rax
        cmovg   %r10, %rax              /* clamp to n-1 (never out of bounds) */
        cmpq    %r14, (%rsi,%rax,8)     /* sorted[index] ? key */
        leaq    (%rbx,%r9), %rax        /* pos + s */
        cmovl   %rax, %rbx              /* take the step if sorted[index] < key */

        /* ---------------- lane 1 : pos %rbp, key %r15 ---------------- */
        leaq    -1(%rbp,%r9), %rax
        cmpq    %r10, %rax
        cmovg   %r10, %rax
        cmpq    %r15, (%rsi,%rax,8)
        leaq    (%rbp,%r9), %rax
        cmovl   %rax, %rbp

        /* ---------------- lane 2 : pos %r12, key %rdi ---------------- */
        leaq    -1(%r12,%r9), %rax
        cmpq    %r10, %rax
        cmovg   %r10, %rax
        cmpq    %rdi, (%rsi,%rax,8)
        leaq    (%r12,%r9), %rax
        cmovl   %rax, %r12

        /* ---------------- lane 3 : pos %r13, key %r11 ---------------- */
        leaq    -1(%r13,%r9), %rax
        cmpq    %r10, %rax
        cmovg   %r10, %rax
        cmpq    %r11, (%rsi,%rax,8)
        leaq    (%r13,%r9), %rax
        cmovl   %rax, %r13

        shrq    $1, %r9
        jnz     .Lstep

        /* results : idx = min(pos, n), with n = (n-1) + 1 */
        leaq    1(%r10), %rax

        cmpq    %r10, %rbx
        cmovg   %rax, %rbx
        movq    %rbx, (%r8)

        cmpq    %r10, %rbp
        cmovg   %rax, %rbp
        movq    %rbp, 8(%r8)

        cmpq    %r10, %r12
        cmovg   %rax, %r12
        movq    %r12, 16(%r8)

        cmpq    %r10, %r13
        cmovg   %rax, %r13
        movq    %r13, 24(%r8)

        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lblocks

        /* ---------- leftover queries (q mod 4) ---------- */
        .p2align 4
.Lsingle:
        testq   %rdx, %rdx
        jz      .Ldone

        movq    (%rcx), %r14            /* key */
        xorl    %ebx, %ebx              /* pos = 0 */
        movq    (%rsp), %r9             /* s = p */

        .p2align 4
.Lsingle_step:
        leaq    -1(%rbx,%r9), %rax
        cmpq    %r10, %rax
        cmovg   %r10, %rax
        cmpq    %r14, (%rsi,%rax,8)
        leaq    (%rbx,%r9), %rax
        cmovl   %rax, %rbx
        shrq    $1, %r9
        jnz     .Lsingle_step

        leaq    1(%r10), %rax
        cmpq    %r10, %rbx
        cmovg   %rax, %rbx
        movq    %rbx, (%r8)

        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Lsingle

.Ldone:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
