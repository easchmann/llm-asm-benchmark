/*
 * lower_bound(n, sorted, q, keys, idx)            x86-64 / System V / GNU as
 *
 *   rdi = n      number of elements in sorted
 *   rsi = sorted ascending array of "long", possibly with duplicates
 *   rdx = q      number of queries
 *   rcx = keys   query keys
 *   r8  = idx    result array (output only)
 *
 *   idx[t] = min { i : i == n || sorted[i] >= keys[t] }
 *
 * The search is a branchless binary search over the range [base, base+size)
 * which never touches memory outside sorted[0 .. n-1]:
 *
 *      base = 0;  size = n;
 *      while (size > 1) {
 *          half = size / 2;
 *          if (sorted[base + half] < key)  base += half;
 *          size -= half;               // size = ceil(size/2)
 *      }
 *      base += (sorted[base] < key);
 *
 * Invariants (proved easily by induction):
 *      sorted[i] <  key  for all i <  base
 *      sorted[i] >= key  for all i >= base+size
 * and base + size <= n, so sorted[base+half] and the final sorted[base]
 * are always inside the array.  Because size only depends on n, every
 * search performs exactly the same number of steps, which makes it
 * possible to interleave four independent searches inside one loop in
 * order to hide the load latency of the dependent probe chain.
 *
 * Registers used:
 *   r13 = sorted base      r14 = keys cursor     r15 = idx cursor
 *   rbp = size             rbx = half
 *   r8/r9/r10/r11 = the four keys
 *   rdi/rsi/rdx/rcx = the four running bases
 *   rax = temporary index  r12 = loop counter
 *   (%rsp) = n (saved across the searches)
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
        pushq   %rdi                    /* remember n */

        movq    %rsi, %r13              /* sorted */
        movq    %rcx, %r14              /* keys   */
        movq    %r8,  %r15              /* idx    */

        movq    %rdx, %r12              /* r12 = q & 3 : single-search tail */
        andq    $3, %r12
        shrq    $2, %rdx                /* rdx = q >> 2 : number of groups  */

        /* ----------------------------------------------------------------
         * tail: 0..3 remaining queries, one plain (branchless) search each
         * ---------------------------------------------------------------- */
        testq   %r12, %r12
        jz      .Lgroup_setup

.Ltail:
        movq    (%r14), %r8             /* key                     */
        xorl    %edi, %edi              /* base = 0                */
        movq    (%rsp), %rbp            /* size = n                */
        cmpq    $2, %rbp
        jb      .Ltail_fix

.Ltail_loop:
        movq    %rbp, %rbx
        shrq    $1, %rbx                /* half = size >> 1        */
        leaq    (%rdi,%rbx), %rax       /* base + half             */
        cmpq    %r8, (%r13,%rax,8)      /* flags: sorted[..] - key */
        cmovlq  %rax, %rdi              /* base += half if < key   */
        subq    %rbx, %rbp              /* size -= half            */
        cmpq    $2, %rbp
        jae     .Ltail_loop

.Ltail_fix:
        leaq    1(%rdi), %rax           /* base + 1                */
        cmpq    %r8, (%r13,%rdi,8)      /* sorted[base] - key      */
        cmovlq  %rax, %rdi              /* base += (sorted[base] < key) */
        movq    %rdi, (%r15)
        addq    $8, %r14
        addq    $8, %r15
        decq    %r12
        jne     .Ltail

        /* ----------------------------------------------------------------
         * groups of four interleaved searches
         * ---------------------------------------------------------------- */
.Lgroup_setup:
        movq    %rdx, %r12
        testq   %r12, %r12
        jz      .Ldone

.Lgroup:
        movq    (%r14),   %r8           /* four keys at once       */
        movq    8(%r14),  %r9
        movq    16(%r14), %r10
        movq    24(%r14), %r11
        addq    $32, %r14

        xorl    %edi, %edi              /* four bases = 0          */
        xorl    %esi, %esi
        xorl    %edx, %edx
        xorl    %ecx, %ecx

        movq    (%rsp), %rbp            /* size = n                */
        cmpq    $2, %rbp
        jb      .Lgroup_fix

.Lgroup_loop:
        movq    %rbp, %rbx
        shrq    $1, %rbx                /* half = size >> 1        */

        leaq    (%rdi,%rbx), %rax
        cmpq    %r8,  (%r13,%rax,8)
        cmovlq  %rax, %rdi

        leaq    (%rsi,%rbx), %rax
        cmpq    %r9,  (%r13,%rax,8)
        cmovlq  %rax, %rsi

        leaq    (%rdx,%rbx), %rax
        cmpq    %r10, (%r13,%rax,8)
        cmovlq  %rax, %rdx

        leaq    (%rcx,%rbx), %rax
        cmpq    %r11, (%r13,%rax,8)
        cmovlq  %rax, %rcx

        subq    %rbx, %rbp              /* size -= half            */
        cmpq    $2, %rbp
        jae     .Lgroup_loop

.Lgroup_fix:
        leaq    1(%rdi), %rax
        cmpq    %r8,  (%r13,%rdi,8)
        cmovlq  %rax, %rdi
        movq    %rdi, (%r15)

        leaq    1(%rsi), %rax
        cmpq    %r9,  (%r13,%rsi,8)
        cmovlq  %rax, %rsi
        movq    %rsi, 8(%r15)

        leaq    1(%rdx), %rax
        cmpq    %r10, (%r13,%rdx,8)
        cmovlq  %rax, %rdx
        movq    %rdx, 16(%r15)

        leaq    1(%rcx), %rax
        cmpq    %r11, (%r13,%rcx,8)
        cmovlq  %rax, %rcx
        movq    %rcx, 24(%r15)

        addq    $32, %r15
        decq    %r12
        jne     .Lgroup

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
