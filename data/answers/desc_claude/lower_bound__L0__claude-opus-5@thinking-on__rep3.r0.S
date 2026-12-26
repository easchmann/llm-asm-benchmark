        .text
        .globl  lower_bound
        .type   lower_bound, @function

# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rdi                    # [rsp] = n   (rsp stays 16-byte aligned)

        testq   %rdx, %rdx
        jle     .Ldone
        cmpq    $4, %rdx
        jl      .Ltail

# ---------------- 4 queries at a time ----------------
        .p2align 4
.Lblock:
        movq    (%rcx), %r13            # keys
        movq    8(%rcx), %r14
        movq    16(%rcx), %r15
        movq    24(%rcx), %rbx
        xorl    %r9d, %r9d              # bases
        xorl    %r10d, %r10d
        xorl    %r11d, %r11d
        xorl    %r12d, %r12d
        movq    (%rsp), %rbp            # len = n
        cmpq    $1, %rbp
        jle     .Lblkfinal

        .p2align 4
.Lblkloop:
        movq    %rbp, %rdi
        shrq    $1, %rdi                # half = len >> 1
        subq    %rdi, %rbp              # len -= half

        leaq    (%r9,%rdi), %rax        # base + half
        cmpq    -8(%rsi,%rax,8), %r13   # key - sorted[base+half-1]
        cmovgq  %rax, %r9               # sorted[m] < key  ->  base += half

        leaq    (%r10,%rdi), %rax
        cmpq    -8(%rsi,%rax,8), %r14
        cmovgq  %rax, %r10

        leaq    (%r11,%rdi), %rax
        cmpq    -8(%rsi,%rax,8), %r15
        cmovgq  %rax, %r11

        leaq    (%r12,%rdi), %rax
        cmpq    -8(%rsi,%rax,8), %rbx
        cmovgq  %rax, %r12

        cmpq    $1, %rbp
        jg      .Lblkloop

.Lblkfinal:
        leaq    1(%r9), %rax
        cmpq    (%rsi,%r9,8), %r13
        cmovgq  %rax, %r9

        leaq    1(%r10), %rax
        cmpq    (%rsi,%r10,8), %r14
        cmovgq  %rax, %r10

        leaq    1(%r11), %rax
        cmpq    (%rsi,%r11,8), %r15
        cmovgq  %rax, %r11

        leaq    1(%r12), %rax
        cmpq    (%rsi,%r12,8), %rbx
        cmovgq  %rax, %r12

        movq    %r9, (%r8)
        movq    %r10, 8(%r8)
        movq    %r11, 16(%r8)
        movq    %r12, 24(%r8)

        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rdx
        cmpq    $4, %rdx
        jge     .Lblock

# ---------------- remaining 1..3 queries ----------------
.Ltail:
        testq   %rdx, %rdx
        jle     .Ldone

        .p2align 4
.Ltailloop:
        movq    (%rcx), %r13
        xorl    %r9d, %r9d
        movq    (%rsp), %rbp
        cmpq    $1, %rbp
        jle     .Ltfinal

        .p2align 4
.Ltloop:
        movq    %rbp, %rdi
        shrq    $1, %rdi
        subq    %rdi, %rbp
        leaq    (%r9,%rdi), %rax
        cmpq    -8(%rsi,%rax,8), %r13
        cmovgq  %rax, %r9
        cmpq    $1, %rbp
        jg      .Ltloop

.Ltfinal:
        leaq    1(%r9), %rax
        cmpq    (%rsi,%r9,8), %r13
        cmovgq  %rax, %r9
        movq    %r9, (%r8)

        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Ltailloop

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
