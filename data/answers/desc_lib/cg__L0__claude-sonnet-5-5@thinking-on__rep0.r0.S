        .text
        .globl  cg
        .type   cg, @function

# apply: rdi=u, rsi=v; r12=nx, r13=ny, r14=nz
# clobbers rax, rcx, rdx, r8-r11, xmm0, xmm7
.Lapply:
        movq    $0x4018000000000000, %rax
        movq    %rax, %xmm7
        movq    %r13, %rax
        imulq   %r14, %rax              # stride = ny*nz
        xorq    %r11, %r11              # c
        xorq    %r8, %r8                # i
.Lai:
        xorq    %r9, %r9                # j
.Laj:
        xorq    %r10, %r10              # k
.Lak:
        movapd  %xmm7, %xmm0
        mulsd   (%rdi,%r11,8), %xmm0
        testq   %r8, %r8
        jz      1f
        movq    %r11, %rdx
        subq    %rax, %rdx
        subsd   (%rdi,%rdx,8), %xmm0
1:
        leaq    -1(%r12), %rdx
        cmpq    %rdx, %r8
        jge     2f
        leaq    (%r11,%rax), %rdx
        subsd   (%rdi,%rdx,8), %xmm0
2:
        testq   %r9, %r9
        jz      3f
        movq    %r11, %rdx
        subq    %r14, %rdx
        subsd   (%rdi,%rdx,8), %xmm0
3:
        leaq    -1(%r13), %rdx
        cmpq    %rdx, %r9
        jge     4f
        leaq    (%r11,%r14), %rdx
        subsd   (%rdi,%rdx,8), %xmm0
4:
        testq   %r10, %r10
        jz      5f
        subsd   -8(%rdi,%r11,8), %xmm0
5:
        leaq    -1(%r14), %rdx
        cmpq    %rdx, %r10
        jge     6f
        subsd   8(%rdi,%r11,8), %xmm0
6:
        movsd   %xmm0, (%rsi,%r11,8)
        incq    %r11
        incq    %r10
        cmpq    %r14, %r10
        jl      .Lak
        incq    %r9
        cmpq    %r13, %r9
        jl      .Laj
        incq    %r8
        cmpq    %r12, %r8
        jl      .Lai
        ret

# dot: rdi=a, rsi=b, rdx=n -> xmm0
.Ldot:
        xorpd   %xmm0, %xmm0
        xorq    %rcx, %rcx
1:
        movsd   (%rdi,%rcx,8), %xmm1
        mulsd   (%rsi,%rcx,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %rcx
        cmpq    %rdx, %rcx
        jl      1b
        ret

cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    56(%rsp), %rax          # work
        subq    $48, %rsp
        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r15
        movq    %r8, %rbx               # b
        movq    %r9, %rbp               # x
        movq    %r12, %rcx
        imulq   %r13, %rcx
        imulq   %r14, %rcx              # n
        movq    %rcx, 24(%rsp)
        movq    %rax, 0(%rsp)           # r
        leaq    (%rax,%rcx,8), %rdx
        movq    %rdx, 8(%rsp)           # p
        leaq    (%rdx,%rcx,8), %rdx
        movq    %rdx, 16(%rsp)          # q

        movq    %rbp, %rdi
        movq    16(%rsp), %rsi
        call    .Lapply

        movq    0(%rsp), %rsi           # r
        movq    8(%rsp), %rdx           # p
        movq    16(%rsp), %rdi          # q
        movq    24(%rsp), %r8
        xorq    %rcx, %rcx
1:
        movsd   (%rbx,%rcx,8), %xmm0
        subsd   (%rdi,%rcx,8), %xmm0
        movsd   %xmm0, (%rsi,%rcx,8)
        movsd   %xmm0, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %r8, %rcx
        jl      1b

        movq    0(%rsp), %rdi
        movq    0(%rsp), %rsi
        movq    24(%rsp), %rdx
        call    .Ldot
        movsd   %xmm0, 32(%rsp)

.Lloop:
        testq   %r15, %r15
        jle     .Ldone
        movq    8(%rsp), %rdi
        movq    16(%rsp), %rsi
        call    .Lapply

        movq    8(%rsp), %rdi
        movq    16(%rsp), %rsi
        movq    24(%rsp), %rdx
        call    .Ldot
        movsd   32(%rsp), %xmm1
        divsd   %xmm0, %xmm1            # alpha
        movsd   %xmm1, 40(%rsp)

        movq    8(%rsp), %rax           # p
        movq    16(%rsp), %rdx          # q
        movq    0(%rsp), %rsi           # r
        movq    24(%rsp), %r8
        xorq    %rcx, %rcx
2:
        movapd  %xmm1, %xmm2
        mulsd   (%rax,%rcx,8), %xmm2
        addsd   (%rbp,%rcx,8), %xmm2
        movsd   %xmm2, (%rbp,%rcx,8)
        movapd  %xmm1, %xmm3
        mulsd   (%rdx,%rcx,8), %xmm3
        movsd   (%rsi,%rcx,8), %xmm4
        subsd   %xmm3, %xmm4
        movsd   %xmm4, (%rsi,%rcx,8)
        incq    %rcx
        cmpq    %r8, %rcx
        jl      2b

        movq    0(%rsp), %rdi
        movq    0(%rsp), %rsi
        movq    24(%rsp), %rdx
        call    .Ldot
        movapd  %xmm0, %xmm1            # rr_new
        movapd  %xmm0, %xmm5
        divsd   32(%rsp), %xmm5         # beta
        movsd   %xmm1, 32(%rsp)

        movq    8(%rsp), %rax           # p
        movq    0(%rsp), %rsi           # r
        movq    24(%rsp), %r8
        xorq    %rcx, %rcx
3:
        movapd  %xmm5, %xmm2
        mulsd   (%rax,%rcx,8), %xmm2
        addsd   (%rsi,%rcx,8), %xmm2
        movsd   %xmm2, (%rax,%rcx,8)
        incq    %rcx
        cmpq    %r8, %rcx
        jl      3b

        decq    %r15
        jmp     .Lloop

.Ldone:
        movsd   32(%rsp), %xmm0
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
