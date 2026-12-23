    .text
    .globl cg
    .type cg, @function

# APPLY src, dst : dst = A(src)
# uses rax(i), rcx(j), rdx(k), rdi(byte offset), rsi(temp), xmm0
# r12 = nx, r13 = ny, r14 = nz, r15 = i-stride bytes, rbp = j-stride bytes, xmm15 = 6.0
.macro APPLY src, dst
    xorl    %eax, %eax
    xorl    %edi, %edi
1000\@:
    xorl    %ecx, %ecx
1001\@:
    xorl    %edx, %edx
1002\@:
    movsd   (\src,%rdi), %xmm0
    mulsd   %xmm15, %xmm0
    # i-1
    testq   %rax, %rax
    jle     1003\@
    leaq    (\src,%rdi), %rsi
    subq    %r15, %rsi
    subsd   (%rsi), %xmm0
1003\@:
    # i+1
    leaq    1(%rax), %rsi
    cmpq    %r12, %rsi
    jge     1004\@
    leaq    (\src,%rdi), %rsi
    subsd   (%rsi,%r15), %xmm0
1004\@:
    # j-1
    testq   %rcx, %rcx
    jle     1005\@
    leaq    (\src,%rdi), %rsi
    subq    %rbp, %rsi
    subsd   (%rsi), %xmm0
1005\@:
    # j+1
    leaq    1(%rcx), %rsi
    cmpq    %r13, %rsi
    jge     1006\@
    leaq    (\src,%rdi), %rsi
    subsd   (%rsi,%rbp), %xmm0
1006\@:
    # k-1
    testq   %rdx, %rdx
    jle     1007\@
    subsd   -8(\src,%rdi), %xmm0
1007\@:
    # k+1
    leaq    1(%rdx), %rsi
    cmpq    %r14, %rsi
    jge     1008\@
    subsd   8(\src,%rdi), %xmm0
1008\@:
    movsd   %xmm0, (\dst,%rdi)
    addq    $8, %rdi
    incq    %rdx
    cmpq    %r14, %rdx
    jl      1002\@
    incq    %rcx
    cmpq    %r13, %rcx
    jl      1001\@
    incq    %rax
    cmpq    %r12, %rax
    jl      1000\@
.endm

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r10          # work -> r
    subq    $24, %rsp

    movq    %rdi, %r12              # nx
    movq    %rsi, %r13              # ny
    movq    %rdx, %r14              # nz
    movq    %rcx, 0(%rsp)           # iters

    movq    %r14, %rbp
    shlq    $3, %rbp                # j stride bytes
    movq    %r13, %r15
    imulq   %r14, %r15              # ny*nz
    movq    %r15, %rax
    imulq   %r12, %rax              # N
    shlq    $3, %rax
    movq    %rax, 8(%rsp)           # N bytes
    shlq    $3, %r15                # i stride bytes

    leaq    (%r10,%rax), %r11       # p
    leaq    (%r11,%rax), %rbx       # q

    movsd   .Lsix(%rip), %xmm15

    # r = A(x)
    APPLY   %r9, %r10

    # r = b - r ; p = r ; rr = r.r
    xorpd   %xmm14, %xmm14
    xorl    %eax, %eax
.Linit:
    movsd   (%r8,%rax), %xmm0
    subsd   (%r10,%rax), %xmm0
    movsd   %xmm0, (%r10,%rax)
    movsd   %xmm0, (%r11,%rax)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm14
    addq    $8, %rax
    cmpq    8(%rsp), %rax
    jl      .Linit

    cmpq    $0, 0(%rsp)
    jle     .Ldone

.Liter:
    # q = A(p)
    APPLY   %r11, %rbx

    # pq = p.q
    xorpd   %xmm1, %xmm1
    xorl    %eax, %eax
.Lpq:
    movsd   (%r11,%rax), %xmm0
    mulsd   (%rbx,%rax), %xmm0
    addsd   %xmm0, %xmm1
    addq    $8, %rax
    cmpq    8(%rsp), %rax
    jl      .Lpq

    movapd  %xmm14, %xmm2
    divsd   %xmm1, %xmm2            # alpha

    # x += alpha*p ; r -= alpha*q ; rr_new = r.r
    xorpd   %xmm3, %xmm3
    xorl    %eax, %eax
.Lupd:
    movsd   (%r11,%rax), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r9,%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%rax)
    movsd   (%rbx,%rax), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r10,%rax), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rax)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm3
    addq    $8, %rax
    cmpq    8(%rsp), %rax
    jl      .Lupd

    movapd  %xmm3, %xmm4
    divsd   %xmm14, %xmm4           # beta = rr_new / rr

    # p = r + beta*p
    xorl    %eax, %eax
.Lp:
    movsd   (%r11,%rax), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   (%r10,%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax)
    addq    $8, %rax
    cmpq    8(%rsp), %rax
    jl      .Lp

    movapd  %xmm3, %xmm14           # rr = rr_new
    decq    0(%rsp)
    jnz     .Liter

.Ldone:
    movapd  %xmm14, %xmm0
    addq    $24, %rsp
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
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
