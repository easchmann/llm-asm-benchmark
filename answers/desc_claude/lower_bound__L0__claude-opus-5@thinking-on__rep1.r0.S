        .text
        .globl  lower_bound
        .type   lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %r8, %rbp               /* rbp = idx out pointer        */
        pushq   %rsi                    /* [rsp] = sorted base pointer  */

/* ---------------- main loop: 4 queries at a time ---------------- */
.Lgroup:
        cmpq    $4, %rdx
        jl      .Ltail

        movq    (%rsp), %rsi            /* sorted */
        movq    %rsi, %r8               /* base0 */
        movq    %rsi, %r9               /* base1 */
        movq    %rsi, %r10              /* base2 */
        movq    %rsi, %r11              /* base3 */

        movq    (%rcx), %r12            /* key0 */
        movq    8(%rcx), %r13           /* key1 */
        movq    16(%rcx), %r14          /* key2 */
        movq    24(%rcx), %r15          /* key3 */

        movq    %rdi, %rbx              /* len = n */
        cmpq    $1, %rbx
        jle     .Lfin4

        .p2align 4
.Lbs4:
        movq    %rbx, %rax
        shrq    $1, %rax                /* half = len / 2  (>= 1) */
        subq    %rax, %rbx              /* len -= half            */

        leaq    (%r8,%rax,8), %rsi      /* base0 + half */
        cmpq    %r12, -8(%rsi)          /* base0[half-1] - key0 */
        cmovlq  %rsi, %r8

        leaq    (%r9,%rax,8), %rsi
        cmpq    %r13, -8(%rsi)
        cmovlq  %rsi, %r9

        leaq    (%r10,%rax,8), %rsi
        cmpq    %r14, -8(%rsi)
        cmovlq  %rsi, %r10

        leaq    (%r11,%rax,8), %rsi
        cmpq    %r15, -8(%rsi)
        cmovlq  %rsi, %r11

        cmpq    $1, %rbx
        jg      .Lbs4

.Lfin4:                                 /* len == 1: one last compare */
        leaq    8(%r8), %rsi
        cmpq    %r12, (%r8)
        cmovlq  %rsi, %r8

        leaq    8(%r9), %rsi
        cmpq    %r13, (%r9)
        cmovlq  %rsi, %r9

        leaq    8(%r10), %rsi
        cmpq    %r14, (%r10)
        cmovlq  %rsi, %r10

        leaq    8(%r11), %rsi
        cmpq    %r15, (%r11)
        cmovlq  %rsi, %r11

        movq    (%rsp), %rsi            /* sorted */
        subq    %rsi, %r8
        subq    %rsi, %r9
        subq    %rsi, %r10
        subq    %rsi, %r11
        sarq    $3, %r8
        sarq    $3, %r9
        sarq    $3, %r10
        sarq    $3, %r11
        movq    %r8, (%rbp)
        movq    %r9, 8(%rbp)
        movq    %r10, 16(%rbp)
        movq    %r11, 24(%rbp)

        addq    $32, %rcx
        addq    $32, %rbp
        subq    $4, %rdx
        jmp     .Lgroup

/* ---------------- tail: remaining 0..3 queries ---------------- */
.Ltail:
        testq   %rdx, %rdx
        jle     .Ldone

        movq    (%rsp), %r8             /* base = sorted */
        movq    (%rcx), %r12            /* key  */
        movq    %rdi, %rbx              /* len = n */
        cmpq    $1, %rbx
        jle     .Lfin1

        .p2align 4
.Lbs1:
        movq    %rbx, %rax
        shrq    $1, %rax
        subq    %rax, %rbx
        leaq    (%r8,%rax,8), %rsi
        cmpq    %r12, -8(%rsi)
        cmovlq  %rsi, %r8
        cmpq    $1, %rbx
        jg      .Lbs1

.Lfin1:
        leaq    8(%r8), %rsi
        cmpq    %r12, (%r8)
        cmovlq  %rsi, %r8

        subq    (%rsp), %r8
        sarq    $3, %r8
        movq    %r8, (%rbp)

        addq    $8, %rcx
        addq    $8, %rbp
        decq    %rdx
        jmp     .Ltail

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
