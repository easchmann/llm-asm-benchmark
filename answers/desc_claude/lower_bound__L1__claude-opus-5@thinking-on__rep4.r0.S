/* call-id: 170596 */
/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)                     */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

/* stack frame:
     0(%rsp) : remaining query count
     8(%rsp) : loLess   = n - P + 1
    16(%rsp) : v0       = sorted[n - P]
   register use:
     %rsi sorted   %r11 keys ptr   %r8 idx ptr
     %r9  P/2      %r12 current step s
     %rax value temp   %rcx index temp
     %rbx %rbp %rdi %rdx %r10 %r13 %r14 %r15 : the 8 running "lo" values
*/

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        movq    %rcx, %r11              /* keys pointer            */
        movq    %rdx, 0(%rsp)           /* remaining = q           */

        testq   %rdi, %rdi
        jle     .Lnzero                 /* defensive: n <= 0       */

        bsrq    %rdi, %rcx              /* k = floor(log2 n)       */
        movl    $1, %eax
        shlq    %cl, %rax               /* P = 1 << k              */
        movq    %rax, %r9
        shrq    $1, %r9                 /* P/2                     */
        subq    %rax, %rdi              /* xinit = n - P           */
        leaq    1(%rdi), %rax
        movq    %rax, 8(%rsp)           /* loLess = n - P + 1      */
        movq    (%rsi,%rdi,8), %rax     /* v0 = sorted[n - P]      */
        movq    %rax, 16(%rsp)

/* ------------------------------------------------------------------ */
/* main loop: 8 queries at a time                                     */
/* ------------------------------------------------------------------ */
        .p2align 4
.Lg8:
        cmpq    $8, 0(%rsp)
        jb      .Ltail

        movq    16(%rsp), %rax          /* v0, shared first probe  */
        xorl    %ebx, %ebx
        xorl    %ebp, %ebp
        xorl    %edi, %edi
        xorl    %edx, %edx
        xorl    %r10d, %r10d
        xorl    %r13d, %r13d
        xorl    %r14d, %r14d
        xorl    %r15d, %r15d

        cmpq    0(%r11), %rax
        cmovl   8(%rsp), %rbx
        cmpq    8(%r11), %rax
        cmovl   8(%rsp), %rbp
        cmpq    16(%r11), %rax
        cmovl   8(%rsp), %rdi
        cmpq    24(%r11), %rax
        cmovl   8(%rsp), %rdx
        cmpq    32(%r11), %rax
        cmovl   8(%rsp), %r10
        cmpq    40(%r11), %rax
        cmovl   8(%rsp), %r13
        cmpq    48(%r11), %rax
        cmovl   8(%rsp), %r14
        cmpq    56(%r11), %rax
        cmovl   8(%rsp), %r15

        movq    %r9, %r12               /* s = P/2                 */
        testq   %r12, %r12
        jz      .Lst8

        .p2align 4
.Llv8:
        leaq    (%rbx,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    0(%r11), %rax
        cmovl   %rcx, %rbx

        leaq    (%rbp,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    8(%r11), %rax
        cmovl   %rcx, %rbp

        leaq    (%rdi,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    16(%r11), %rax
        cmovl   %rcx, %rdi

        leaq    (%rdx,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    24(%r11), %rax
        cmovl   %rcx, %rdx

        leaq    (%r10,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    32(%r11), %rax
        cmovl   %rcx, %r10

        leaq    (%r13,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    40(%r11), %rax
        cmovl   %rcx, %r13

        leaq    (%r14,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    48(%r11), %rax
        cmovl   %rcx, %r14

        leaq    (%r15,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    56(%r11), %rax
        cmovl   %rcx, %r15

        shrq    $1, %r12
        jnz     .Llv8

.Lst8:
        movq    %rbx, 0(%r8)
        movq    %rbp, 8(%r8)
        movq    %rdi, 16(%r8)
        movq    %rdx, 24(%r8)
        movq    %r10, 32(%r8)
        movq    %r13, 40(%r8)
        movq    %r14, 48(%r8)
        movq    %r15, 56(%r8)

        addq    $64, %r11
        addq    $64, %r8
        subq    $8, 0(%rsp)
        jmp     .Lg8

/* ------------------------------------------------------------------ */
/* tail: remaining 0..7 queries, one at a time                        */
/* ------------------------------------------------------------------ */
        .p2align 4
.Ltail:
        cmpq    $0, 0(%rsp)
        je      .Ldone

        .p2align 4
.Lt1:
        movq    16(%rsp), %rax
        xorl    %ebx, %ebx
        cmpq    (%r11), %rax
        cmovl   8(%rsp), %rbx

        movq    %r9, %r12
        testq   %r12, %r12
        jz      .Lts1
        .p2align 4
.Ltl1:
        leaq    (%rbx,%r12,1), %rcx
        movq    -8(%rsi,%rcx,8), %rax
        cmpq    (%r11), %rax
        cmovl   %rcx, %rbx
        shrq    $1, %r12
        jnz     .Ltl1
.Lts1:
        movq    %rbx, (%r8)
        addq    $8, %r11
        addq    $8, %r8
        decq    0(%rsp)
        jnz     .Lt1
        jmp     .Ldone

/* ------------------------------------------------------------------ */
/* n <= 0 : every answer is 0                                         */
/* ------------------------------------------------------------------ */
.Lnzero:
        movq    0(%rsp), %rcx
        testq   %rcx, %rcx
        jle     .Ldone
        xorl    %eax, %eax
        .p2align 4
.Lz:
        movq    %rax, (%r8)
        addq    $8, %r8
        decq    %rcx
        jnz     .Lz

.Ldone:
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
