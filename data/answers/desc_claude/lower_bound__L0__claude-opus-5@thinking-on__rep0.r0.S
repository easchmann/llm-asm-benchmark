    .text
    .globl  lower_bound
    .type   lower_bound, @function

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
    subq    $8, %rsp                /* slot for n, keeps rsp 16-aligned */

    movq    %rdi, (%rsp)            /* stash n (rdi becomes scratch)    */

/* ---------------- 4 queries at a time ---------------- */
.Lblock4:
    cmpq    $4, %rdx
    jl      .Ltail

    movq    0(%rcx), %rbp           /* keys of the 4 lanes              */
    movq    8(%rcx), %r12
    movq    16(%rcx), %r13
    movq    24(%rcx), %r14

    movq    %rsi, %r9               /* base pointers                    */
    movq    %rsi, %r10
    movq    %rsi, %r11
    movq    %rsi, %rbx

    movq    (%rsp), %r15            /* len = n                          */
    cmpq    $1, %r15
    jle     .Lfin4

    .p2align 4
.Lloop4:
    movq    %r15, %rax
    shrq    $1, %rax                /* half = len >> 1   (1 <= half < len) */
    subq    %rax, %r15              /* len -= half                      */

    leaq    (%r9,%rax,8), %rdi      /* lane 0 */
    cmpq    %rbp, -8(%rdi)          /* base[half-1] - key               */
    cmovl   %rdi, %r9               /* if less, advance base by half    */

    leaq    (%r10,%rax,8), %rdi     /* lane 1 */
    cmpq    %r12, -8(%rdi)
    cmovl   %rdi, %r10

    leaq    (%r11,%rax,8), %rdi     /* lane 2 */
    cmpq    %r13, -8(%rdi)
    cmovl   %rdi, %r11

    leaq    (%rbx,%rax,8), %rdi     /* lane 3 */
    cmpq    %r14, -8(%rdi)
    cmovl   %rdi, %rbx

    cmpq    $1, %r15
    jg      .Lloop4

.Lfin4:
    /* len == 1: answer = (base - sorted)/8 + (base[0] < key) */
    xorl    %eax, %eax
    cmpq    %rbp, (%r9)
    setl    %al
    subq    %rsi, %r9
    sarq    $3, %r9
    addq    %rax, %r9
    movq    %r9, 0(%r8)

    xorl    %eax, %eax
    cmpq    %r12, (%r10)
    setl    %al
    subq    %rsi, %r10
    sarq    $3, %r10
    addq    %rax, %r10
    movq    %r10, 8(%r8)

    xorl    %eax, %eax
    cmpq    %r13, (%r11)
    setl    %al
    subq    %rsi, %r11
    sarq    $3, %r11
    addq    %rax, %r11
    movq    %r11, 16(%r8)

    xorl    %eax, %eax
    cmpq    %r14, (%rbx)
    setl    %al
    subq    %rsi, %rbx
    sarq    $3, %rbx
    addq    %rax, %rbx
    movq    %rbx, 24(%r8)

    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdx
    jmp     .Lblock4

/* ---------------- remaining queries, one at a time ---------------- */
.Ltail:
    testq   %rdx, %rdx
    jle     .Ldone

    .p2align 4
.Lone:
    movq    (%rcx), %rbp            /* key                              */
    movq    %rsi, %r9               /* base                             */
    movq    (%rsp), %r15            /* len = n                          */
    cmpq    $1, %r15
    jle     .Lfin1

.Lloop1:
    movq    %r15, %rax
    shrq    $1, %rax
    subq    %rax, %r15
    leaq    (%r9,%rax,8), %rdi
    cmpq    %rbp, -8(%rdi)
    cmovl   %rdi, %r9
    cmpq    $1, %r15
    jg      .Lloop1

.Lfin1:
    xorl    %eax, %eax
    cmpq    %rbp, (%r9)
    setl    %al
    subq    %rsi, %r9
    sarq    $3, %r9
    addq    %rax, %r9
    movq    %r9, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lone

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
