    .text
    .globl cg
    .type cg, @function

# STENCIL: computes dst = A * src
#   on entry: %rdx = src pointer, %rdi = dst pointer
#   uses: r12=nx, r13=ny, r14=nz
#   clobbers: rax, rcx, rdx, rdi, r8, r9, r10, r11, xmm0
.macro STENCIL
    movq    %r13, %rax
    imulq   %r14, %rax
    shlq    $3, %rax              # plane stride in bytes = ny*nz*8
    leaq    0(,%r14,8), %rcx      # row stride in bytes = nz*8
    xorq    %r8, %r8              # i = 0
.Li\@:
    xorq    %r9, %r9              # j = 0
.Lj\@:
    xorq    %r10, %r10            # k = 0
.Lk\@:
    movsd   (%rdx), %xmm0
    mulsd   .Lsix(%rip), %xmm0
    testq   %r8, %r8
    jz      1f
    movq    %rdx, %r11
    subq    %rax, %r11
    subsd   (%r11), %xmm0
1:
    leaq    1(%r8), %r11
    cmpq    %r12, %r11
    jae     2f
    subsd   (%rdx,%rax), %xmm0
2:
    testq   %r9, %r9
    jz      3f
    movq    %rdx, %r11
    subq    %rcx, %r11
    subsd   (%r11), %xmm0
3:
    leaq    1(%r9), %r11
    cmpq    %r13, %r11
    jae     4f
    subsd   (%rdx,%rcx), %xmm0
4:
    testq   %r10, %r10
    jz      5f
    subsd   -8(%rdx), %xmm0
5:
    leaq    1(%r10), %r11
    cmpq    %r14, %r11
    jae     6f
    subsd   8(%rdx), %xmm0
6:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdx
    addq    $8, %rdi
    incq    %r10
    cmpq    %r14, %r10
    jb      .Lk\@
    incq    %r9
    cmpq    %r13, %r9
    jb      .Lj\@
    incq    %r8
    cmpq    %r12, %r8
    jb      .Li\@
.endm

cg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    movq    %rdi, %r12            # nx
    movq    %rsi, %r13            # ny
    movq    %rdx, %r14            # nz
    movq    %rcx, %r15            # iters
    movq    %r8,  %rbx            # b
    movq    %r9,  %rbp            # x
    movq    96(%rsp), %rax        # work

    movq    %r12, %rdx
    imulq   %r13, %rdx
    imulq   %r14, %rdx
    movq    %rdx, 0(%rsp)         # N
    movq    %rax, 8(%rsp)         # r
    leaq    (%rax,%rdx,8), %rcx
    movq    %rcx, 16(%rsp)        # p
    leaq    (%rcx,%rdx,8), %rcx
    movq    %rcx, 24(%rsp)        # q

    # q = A x
    movq    %rbp, %rdx
    movq    24(%rsp), %rdi
    STENCIL

    # r = b - q ; p = r ; rr = r.r
    movq    0(%rsp), %rcx
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rdx
    xorq    %rax, %rax
    xorpd   %xmm7, %xmm7
.Linit:
    movsd   (%rbx,%rax,8), %xmm0
    subsd   (%rdx,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    movsd   %xmm0, (%rdi,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm7
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Linit

    testq   %r15, %r15
    jz      .Ldone

.Liter:
    # q = A p
    movq    16(%rsp), %rdx
    movq    24(%rsp), %rdi
    STENCIL

    # pq = p.q
    movq    0(%rsp), %rcx
    movq    16(%rsp), %rsi
    movq    24(%rsp), %rdx
    xorq    %rax, %rax
    xorpd   %xmm1, %xmm1
.Ldot:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   (%rdx,%rax,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Ldot

    # alpha = rr / pq
    movapd  %xmm7, %xmm2
    divsd   %xmm1, %xmm2

    # x += alpha p ; r -= alpha q ; rrnew = r.r
    movq    8(%rsp), %rdi
    xorq    %rax, %rax
    xorpd   %xmm3, %xmm3
.Lupd:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%rbp,%rax,8), %xmm0
    movsd   %xmm0, (%rbp,%rax,8)
    movsd   (%rdx,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm3
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Lupd

    # beta = rrnew / rr ; rr = rrnew
    movapd  %xmm3, %xmm4
    divsd   %xmm7, %xmm4
    movapd  %xmm3, %xmm7

    # p = r + beta p
    xorq    %rax, %rax
.Lpup:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Lpup

    decq    %r15
    jnz     .Liter

.Ldone:
    movapd  %xmm7, %xmm0
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
