    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .text

# STENCIL: q[(%r15)] = A(src[(%rdi)])
# stack: 0=nx-1, 8=ny-1, 16=nz-1, 24=ny*nz, 40=nz, 48=ny, 56=nx
# clobbers rax, rcx, rsi, r10, r11, xmm0, xmm6
.macro STENCIL
    movsd   .Lsix(%rip), %xmm6
    xorq    %r11, %r11
    xorq    %rax, %rax
.Li\@:
    xorq    %rcx, %rcx
.Lj\@:
    xorq    %r10, %r10
.Lk\@:
    movsd   (%rdi,%r11,8), %xmm0
    mulsd   %xmm6, %xmm0
    testq   %rax, %rax
    jz      .La\@
    movq    %r11, %rsi
    subq    24(%rsp), %rsi
    subsd   (%rdi,%rsi,8), %xmm0
.La\@:
    cmpq    0(%rsp), %rax
    je      .Lb\@
    movq    %r11, %rsi
    addq    24(%rsp), %rsi
    subsd   (%rdi,%rsi,8), %xmm0
.Lb\@:
    testq   %rcx, %rcx
    jz      .Lc\@
    movq    %r11, %rsi
    subq    40(%rsp), %rsi
    subsd   (%rdi,%rsi,8), %xmm0
.Lc\@:
    cmpq    8(%rsp), %rcx
    je      .Ld\@
    movq    %r11, %rsi
    addq    40(%rsp), %rsi
    subsd   (%rdi,%rsi,8), %xmm0
.Ld\@:
    testq   %r10, %r10
    jz      .Le\@
    subsd   -8(%rdi,%r11,8), %xmm0
.Le\@:
    cmpq    16(%rsp), %r10
    je      .Lf\@
    subsd   8(%rdi,%r11,8), %xmm0
.Lf\@:
    movsd   %xmm0, (%r15,%r11,8)
    incq    %r11
    incq    %r10
    cmpq    40(%rsp), %r10
    jb      .Lk\@
    incq    %rcx
    cmpq    48(%rsp), %rcx
    jb      .Lj\@
    incq    %rax
    cmpq    56(%rsp), %rax
    jb      .Li\@
.endm

    .globl  cg
    .type   cg, @function
cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r13          # work
    subq    $72, %rsp

    movq    %rdi, 56(%rsp)          # nx
    movq    %rsi, 48(%rsp)          # ny
    movq    %rdx, 40(%rsp)          # nz
    leaq    -1(%rdi), %rax
    movq    %rax, 0(%rsp)
    leaq    -1(%rsi), %rax
    movq    %rax, 8(%rsp)
    leaq    -1(%rdx), %rax
    movq    %rax, 16(%rsp)
    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, 24(%rsp)          # plane = ny*nz
    movq    %r8, 32(%rsp)           # b
    movq    %r9, 64(%rsp)           # x
    imulq   %rdi, %rax
    movq    %rax, %r12              # N
    leaq    (%r13,%r12,8), %r14     # p
    leaq    (%r14,%r12,8), %r15     # q
    movq    %rcx, %rbx              # iters

    # q = A(x)
    movq    %r9, %rdi
    STENCIL

    # r = b - q ; p = r ; rr = r.r
    movq    32(%rsp), %rsi
    xorpd   %xmm7, %xmm7
    xorq    %rax, %rax
.Linit:
    movsd   (%rsi,%rax,8), %xmm0
    subsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    movsd   %xmm0, (%r14,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm7
    incq    %rax
    cmpq    %r12, %rax
    jb      .Linit

    testq   %rbx, %rbx
    jz      .Ldone

.Liter:
    # q = A(p)
    movq    %r14, %rdi
    STENCIL

    # pq = p.q
    xorpd   %xmm1, %xmm1
    xorq    %rax, %rax
.Ldot:
    movsd   (%r14,%rax,8), %xmm0
    mulsd   (%r15,%rax,8), %xmm0
    addsd   %xmm0, %xmm1
    incq    %rax
    cmpq    %r12, %rax
    jb      .Ldot

    movapd  %xmm7, %xmm2
    divsd   %xmm1, %xmm2            # alpha

    # x += alpha*p ; r -= alpha*q ; rrnew = r.r
    movq    64(%rsp), %rsi
    xorpd   %xmm3, %xmm3
    xorq    %rax, %rax
.Lupd:
    movsd   (%r14,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rsi,%rax,8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rsi,%rax,8)
    movsd   (%r15,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r13,%rax,8), %xmm4
    subsd   %xmm0, %xmm4
    movsd   %xmm4, (%r13,%rax,8)
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lupd

    # beta = rrnew/rr ; p = r + beta*p
    movapd  %xmm3, %xmm5
    divsd   %xmm7, %xmm5
    xorq    %rax, %rax
.Lpup:
    movsd   (%r14,%rax,8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   (%r13,%rax,8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%r14,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lpup

    movapd  %xmm3, %xmm7
    decq    %rbx
    jnz     .Liter

.Ldone:
    movapd  %xmm7, %xmm0
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   cg, .-cg

    .section .note.GNU-stack,"",@progbits
