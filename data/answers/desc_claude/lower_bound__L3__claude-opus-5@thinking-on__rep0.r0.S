        .text
        .globl  lower_bound
        .type   lower_bound,@function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx          */

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp
        movq    %rdi, (%rsp)            /* n spilled: frees rdi as a GPR */

        cmpq    $4, %rdx
        jl      .Ltail

/* ---------------- 4 keys per pass ---------------- */
        .p2align 4
.Lblock4:
        movq    (%rcx),   %rbx          /* key0 */
        movq    8(%rcx),  %rbp          /* key1 */
        movq    16(%rcx), %r12          /* key2 */
        movq    24(%rcx), %r13          /* key3 */

        xorl    %eax,  %eax             /* lo0 */
        xorl    %edi,  %edi             /* lo1 */
        xorl    %r14d, %r14d            /* lo2 */
        xorl    %r15d, %r15d            /* lo3 */

        movq    (%rsp), %r9             /* m = n */
        cmpq    $1, %r9
        jle     .Lfinal4

        .p2align 4
.Llevel4:
        movq    %r9,  %r10
        shrq    $1,   %r10              /* h = m >> 1   (m >= 2, so h >= 1) */
        subq    %r10, %r9               /* m -= h       (= ceil(m/2))       */

        leaq    (%rax,%r10), %r11
        cmpq    %rbx, (%rsi,%r11,8)     /* sorted[lo0+h] - key0 */
        cmovlq  %r11, %rax

        leaq    (%rdi,%r10), %r11
        cmpq    %rbp, (%rsi,%r11,8)
        cmovlq  %r11, %rdi

        leaq    (%r14,%r10), %r11
        cmpq    %r12, (%rsi,%r11,8)
        cmovlq  %r11, %r14

        leaq    (%r15,%r10), %r11
        cmpq    %r13, (%rsi,%r11,8)
        cmovlq  %r11, %r15

        cmpq    $1, %r9
        jg      .Llevel4

.Lfinal4:                               /* answer is lo or lo+1 */
        cmpq    %rbx, (%rsi,%rax,8)
        leaq    1(%rax), %r11
        cmovlq  %r11, %rax

        cmpq    %rbp, (%rsi,%rdi,8)
        leaq    1(%rdi), %r11
        cmovlq  %r11, %rdi

        cmpq    %r12, (%rsi,%r14,8)
        leaq    1(%r14), %r11
        cmovlq  %r11, %r14

        cmpq    %r13, (%rsi,%r15,8)
        leaq    1(%r15), %r11
        cmovlq  %r11, %r15

        movq    %rax, (%r8)
        movq    %rdi, 8(%r8)
        movq    %r14, 16(%r8)
        movq    %r15, 24(%r8)

        addq    $32, %rcx
        addq    $32, %r8
        subq    $4,  %rdx
        cmpq    $4,  %rdx
        jge     .Lblock4

/* ---------------- scalar tail (0..3 keys) ---------------- */
.Ltail:
        testq   %rdx, %rdx
        jle     .Ldone

        .p2align 4
.Ltailloop:
        movq    (%rcx), %rbx
        xorl    %eax, %eax
        movq    (%rsp), %r9
        cmpq    $1, %r9
        jle     .Ltfinal

        .p2align 4
.Ltlevel:
        movq    %r9,  %r10
        shrq    $1,   %r10
        subq    %r10, %r9
        leaq    (%rax,%r10), %r11
        cmpq    %rbx, (%rsi,%r11,8)
        cmovlq  %r11, %rax
        cmpq    $1, %r9
        jg      .Ltlevel

.Ltfinal:
        cmpq    %rbx, (%rsi,%rax,8)
        leaq    1(%rax), %r11
        cmovlq  %r11, %rax
        movq    %rax, (%r8)

        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Ltailloop

.Ldone:
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound,.-lower_bound
        .section .note.GNU-stack,"",@progbits
