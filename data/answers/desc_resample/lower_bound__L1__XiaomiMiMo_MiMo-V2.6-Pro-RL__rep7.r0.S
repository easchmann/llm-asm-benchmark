        .text
        .p2align 5
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* SysV amd64 : rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
         *
         * Branchless binary search, three queries in flight at once.
         *
         *   A : lo=r9 , hi=r10 , temp=r11
         *   B : lo=r12, hi=r13 , temp=r14
         *   C : lo=r15, hi=rax , temp=rdi
         *   rbx = scratch (comparison value), rbp = inner loop counter
         *
         *   8(%rsp)  = n-1
         *   16(%rsp) = sorted[n-1]  (sentinel)
         *   24(%rsp) = number of search iterations
         */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        /* n == 0 (defensive): the lower bound is 0 for every key */
        testq   %rdi, %rdi
        jnz     .Lhave_data
        testq   %rdx, %rdx
        jz      .Ldone
        xorq    %rax, %rax
.Lzero_loop:
        movq    %rax, (%r8)
        addq    $8, %r8
        decq    %rdx
        jnz     .Lzero_loop
        jmp     .Ldone

.Lhave_data:
        leaq    -1(%rdi), %rbx              /* rbx = n-1 */
        movq    %rbx, 8(%rsp)
        movq    (%rsi,%rbx,8), %r11         /* sentinel = sorted[n-1] */
        movq    %r11, 16(%rsp)
        bsrq    %rdi, %r11                  /* floor(log2(n)) */
        incq    %r11
        movq    %r11, 24(%rsp)              /* iteration count (>= 1) */

.Lbatch:
        cmpq    $3, %rdx
        jb      .Ltail

        /* --- set up three searches --- */
        movq    8(%rsp), %r11               /* r11 = n-1 */
        xorl    %r9d, %r9d                  /* lo = 0 */
        xorl    %r12d, %r12d
        xorl    %r15d, %r15d
        movq    %r11, %r10                  /* hi = n-1 */
        movq    %r11, %r13
        movq    %r11, %rax

        /* key > sorted[n-1]  ->  seed lo = n-1 (converges to answer n) */
        movq    (%rcx), %rbx
        cmpq    16(%rsp), %rbx
        cmovg   %r11, %r9
        movq    8(%rcx), %rbx
        cmpq    16(%rsp), %rbx
        cmovg   %r11, %r12
        movq    16(%rcx), %rbx
        cmpq    16(%rsp), %rbx
        cmovg   %r11, %r15

        movq    24(%rsp), %rbp

.Linner:
        /* query A */
        leaq    (%r9,%r10), %r11            /* mid = (lo+hi)>>1 */
        shrq    %r11
        movq    (%rsi,%r11,8), %rbx
        cmpq    (%rcx), %rbx                /* value - key */
        cmovge  %r11, %r10                  /* value >= key : hi = mid */
        leaq    1(%r11), %r11
        cmovl   %r11, %r9                   /* value <  key : lo = mid+1 */

        /* query B */
        leaq    (%r12,%r13), %r14
        shrq    %r14
        movq    (%rsi,%r14,8), %rbx
        cmpq    8(%rcx), %rbx
        cmovge  %r14, %r13
        leaq    1(%r14), %r14
        cmovl   %r14, %r12

        /* query C */
        leaq    (%r15,%rax), %rdi
        shrq    %rdi
        movq    (%rsi,%rdi,8), %rbx
        cmpq    16(%rcx), %rbx
        cmovge  %rdi, %rax
        leaq    1(%rdi), %rdi
        cmovl   %rdi, %r15

        decq    %rbp
        jnz     .Linner

        movq    %r9,  (%r8)
        movq    %r12, 8(%r8)
        movq    %r15, 16(%r8)
        addq    $24, %rcx
        addq    $24, %r8
        subq    $3, %rdx
        jmp     .Lbatch

.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

.Ltail_loop:
        movq    8(%rsp), %r11
        xorl    %r9d, %r9d
        movq    %r11, %r10
        movq    (%rcx), %rbx
        cmpq    16(%rsp), %rbx
        cmovg   %r11, %r9
        movq    24(%rsp), %rbp

.Ltail_inner:
        leaq    (%r9,%r10), %r11
        shrq    %r11
        movq    (%rsi,%r11,8), %rbx
        cmpq    (%rcx), %rbx
        cmovge  %r11, %r10
        leaq    1(%r11), %r11
        cmovl   %r11, %r9
        decq    %rbp
        jnz     .Ltail_inner

        movq    %r9, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Ltail_loop

.Ldone:
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
