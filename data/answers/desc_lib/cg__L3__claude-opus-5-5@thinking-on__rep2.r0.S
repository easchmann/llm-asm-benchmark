    .text
    .globl cg
    .type cg, @function

# MATVEC src, dst : dst = A*src  (7-point Laplacian, zero boundary)
# uses rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0; xmm7 = 6.0
.macro MATVEC src, dst
    movq    16(%rsp), %rdi          # nz
    leaq    (,%rdi,8), %rdx         # nz*8
    movq    24(%rsp), %r11
    shlq    $3, %r11                # ny*nz*8
    xorl    %eax, %eax              # idx
    xorl    %r8d, %r8d              # i
.Li\@:
    xorl    %r9d, %r9d              # j
.Lj\@:
    xorl    %r10d, %r10d            # k
.Lk\@:
    leaq    (\src,%rax,8), %rsi
    movsd   (%rsi), %xmm0
    mulsd   %xmm7, %xmm0
    testq   %r10, %r10
    jz      .Ls1\@
    subsd   -8(%rsi), %xmm0
.Ls1\@:
    leaq    1(%r10), %rcx
    cmpq    %rdi, %rcx
    jge     .Ls2\@
    subsd   8(%rsi), %xmm0
.Ls2\@:
    testq   %r9, %r9
    jz      .Ls3\@
    movq    %rsi, %rcx
    subq    %rdx, %rcx
    subsd   (%rcx), %xmm0
.Ls3\@:
    leaq    1(%r9), %rcx
    cmpq    8(%rsp), %rcx
    jge     .Ls4\@
    subsd   (%rsi,%rdx), %xmm0
.Ls4\@:
    testq   %r8, %r8
    jz      .Ls5\@
    movq    %rsi, %rcx
    subq    %r11, %rcx
    subsd   (%rcx), %xmm0
.Ls5\@:
    leaq    1(%r8), %rcx
    cmpq    0(%rsp), %rcx
    jge     .Ls6\@
    subsd   (%rsi,%r11), %xmm0
.Ls6\@:
    movsd   %xmm0, (\dst,%rax,8)
    incq    %rax
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lk\@
    incq    %r9
    cmpq    8(%rsp), %r9
    jl      .Lj\@
    incq    %r8
    cmpq    0(%rsp), %r8
    jl      .Li\@
.endm

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp
    # locals: 0 nx, 8 ny, 16 nz, 24 ny*nz, 32 iters
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, 24(%rsp)
    movq    %rcx, 32(%rsp)
    imulq   %rdi, %rax
    movq    %rax, %r12              # N
    movq    %r8, %r14               # b
    movq    %r9, %r15               # x
    movq    112(%rsp), %rbx         # work -> r
    leaq    (%rbx,%r12,8), %rbp     # p
    leaq    (%rbp,%r12,8), %r13     # q

    movsd   .LC6(%rip), %xmm7

    # q = A x
    MATVEC  %r15, %r13

    # r = b - q ; p = r ; rr = r.r
    pxor    %xmm6, %xmm6
    xorl    %eax, %eax
.Linit:
    movsd   (%r14,%rax,8), %xmm0
    subsd   (%r13,%rax,8), %xmm0
    movsd   %xmm0, (%rbx,%rax,8)
    movsd   %xmm0, (%rbp,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm6
    incq    %rax
    cmpq    %r12, %rax
    jl      .Linit

    cmpq    $0, 32(%rsp)
    jle     .Ldone

.Liter:
    # q = A p
    MATVEC  %rbp, %r13

    # pq = p.q
    pxor    %xmm1, %xmm1
    xorl    %eax, %eax
.Ldot:
    movsd   (%rbp,%rax,8), %xmm0
    mulsd   (%r13,%rax,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %rax
    cmpq    %r12, %rax
    jl      .Ldot

    # alpha = rr / pq
    movapd  %xmm6, %xmm2
    divsd   %xmm1, %xmm2

    # x += alpha p ; r -= alpha q ; rrnew = r.r
    pxor    %xmm3, %xmm3
    xorl    %eax, %eax
.Lupd:
    movsd   (%rbp,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    movsd   (%r13,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rbx,%rax,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rax,8)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm3
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lupd

    # beta = rrnew / rr ; rr = rrnew
    movapd  %xmm3, %xmm4
    divsd   %xmm6, %xmm4
    movapd  %xmm3, %xmm6

    # p = r + beta p
    xorl    %eax, %eax
.Lpup:
    movsd   (%rbp,%rax,8), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%rbx,%rax,8), %xmm0
    movsd   %xmm0, (%rbp,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lpup

    decq    32(%rsp)
    jnz     .Liter

.Ldone:
    movapd  %xmm6, %xmm0
    addq    $56, %rsp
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
