    .text
    .globl cg
    .type cg, @function

# MATVEC srcoff, dstoff : dst = A * src  (pointers at srcoff(%rsp), dstoff(%rsp))
# uses rax, rcx, rdi, r8-r11, xmm0; xmm7 = 6.0
.macro MATVEC srcoff, dstoff
    movq    \srcoff(%rsp), %r8
    movq    \dstoff(%rsp), %r9
    xorq    %rdi, %rdi          # idx
    xorq    %r10, %r10          # i
.Li\@:
    xorq    %r11, %r11          # j
.Lj\@:
    xorq    %rcx, %rcx          # k
.Lk\@:
    movsd   (%r8,%rdi,8), %xmm0
    mulsd   %xmm7, %xmm0
    testq   %r10, %r10
    jz      1f
    movq    %rdi, %rax
    subq    %r15, %rax
    subsd   (%r8,%rax,8), %xmm0
1:
    cmpq    %r12, %r10
    jae     2f
    leaq    (%rdi,%r15), %rax
    subsd   (%r8,%rax,8), %xmm0
2:
    testq   %r11, %r11
    jz      3f
    movq    %rdi, %rax
    subq    %rbx, %rax
    subsd   (%r8,%rax,8), %xmm0
3:
    cmpq    %r13, %r11
    jae     4f
    leaq    (%rdi,%rbx), %rax
    subsd   (%r8,%rax,8), %xmm0
4:
    testq   %rcx, %rcx
    jz      5f
    subsd   -8(%r8,%rdi,8), %xmm0
5:
    cmpq    %r14, %rcx
    jae     6f
    subsd   8(%r8,%rdi,8), %xmm0
6:
    movsd   %xmm0, (%r9,%rdi,8)
    incq    %rdi
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lk\@
    incq    %r11
    cmpq    %r13, %r11
    jbe     .Lj\@
    incq    %r10
    cmpq    %r12, %r10
    jbe     .Li\@
.endm

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp
    # locals: 0 iters, 8 b, 16 x, 24 r, 32 p, 40 q, 48 rr
    movq    %rcx, 0(%rsp)
    movq    %r8, 8(%rsp)
    movq    %r9, 16(%rsp)
    movq    120(%rsp), %rax     # work
    movq    %rax, 24(%rsp)

    movq    %rsi, %r15
    imulq   %rdx, %r15          # sy = ny*nz
    movq    %rdi, %rbp
    imulq   %r15, %rbp          # N
    leaq    (%rax,%rbp,8), %r10
    movq    %r10, 32(%rsp)      # p
    leaq    (%r10,%rbp,8), %r10
    movq    %r10, 40(%rsp)      # q

    movq    %rdx, %rbx          # nz
    leaq    -1(%rdi), %r12
    leaq    -1(%rsi), %r13
    leaq    -1(%rdx), %r14
    movsd   .LC6(%rip), %xmm7

    # q = A x
    MATVEC  16, 40

    # r = b - q ; p = r ; rr = r.r
    movq    8(%rsp), %rsi
    movq    24(%rsp), %rdi
    movq    32(%rsp), %rdx
    movq    40(%rsp), %rcx
    xorpd   %xmm1, %xmm1
    xorq    %rax, %rax
.Linit:
    movsd   (%rsi,%rax,8), %xmm0
    subsd   (%rcx,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    movsd   %xmm0, (%rdx,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1
    incq    %rax
    cmpq    %rbp, %rax
    jb      .Linit
    movsd   %xmm1, 48(%rsp)

.Liter:
    cmpq    $0, 0(%rsp)
    je      .Ldone

    # q = A p
    MATVEC  32, 40

    # pq = p.q
    movq    32(%rsp), %rdx
    movq    40(%rsp), %rcx
    xorpd   %xmm1, %xmm1
    xorq    %rax, %rax
.Lpq:
    movsd   (%rdx,%rax,8), %xmm0
    mulsd   (%rcx,%rax,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %rax
    cmpq    %rbp, %rax
    jb      .Lpq

    movsd   48(%rsp), %xmm2
    divsd   %xmm1, %xmm2        # alpha

    # x += alpha p ; r -= alpha q ; rrnew = r.r
    movq    16(%rsp), %rsi
    movq    24(%rsp), %rdi
    movq    32(%rsp), %rdx
    movq    40(%rsp), %rcx
    xorpd   %xmm1, %xmm1
    xorq    %rax, %rax
.Lupd:
    movsd   (%rdx,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    movsd   (%rcx,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rdi,%rax,8), %xmm3
    subsd   %xmm0, %xmm3
    movsd   %xmm3, (%rdi,%rax,8)
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm1
    incq    %rax
    cmpq    %rbp, %rax
    jb      .Lupd

    movapd  %xmm1, %xmm4
    divsd   48(%rsp), %xmm4     # beta
    movsd   %xmm1, 48(%rsp)

    # p = r + beta p
    xorq    %rax, %rax
.Lp:
    movsd   (%rdx,%rax,8), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rbp, %rax
    jb      .Lp

    decq    0(%rsp)
    jmp     .Liter

.Ldone:
    movsd   48(%rsp), %xmm0
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size cg, .-cg

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
