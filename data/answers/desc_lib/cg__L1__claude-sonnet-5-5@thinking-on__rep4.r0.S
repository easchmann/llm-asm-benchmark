    .text
    .globl cg
    .type cg, @function
cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp
    movq 80(%rsp), %rbx          # work (r)
    movq %rdi, %r12              # nx
    movq %rsi, %r13              # ny
    movq %rdx, %r14              # nz
    movq %rcx, (%rsp)            # iters
    movq %r8, 16(%rsp)           # b
    movq %r9, %rbp               # x
    movq %r13, %r15
    imulq %r14, %r15             # ny*nz
    movq %r15, %rax
    imulq %r12, %rax             # N
    movq %rax, 8(%rsp)
    movq %rbp, %rdi
    movq %rax, %rsi
    shlq $4, %rsi
    addq %rbx, %rsi              # q = work + 2N
    call .Lapply
    movq 8(%rsp), %r11
    leaq (%rbx,%r11,8), %rdx     # p
    movq %r11, %rcx
    shlq $4, %rcx
    addq %rbx, %rcx              # q
    movq 16(%rsp), %r8
    xorps %xmm8, %xmm8
    xorl %eax, %eax
.Linit:
    movsd (%r8,%rax,8), %xmm0
    subsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    movsd %xmm0, (%rdx,%rax,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm8
    incq %rax
    cmpq %r11, %rax
    jb .Linit
.Lmain:
    cmpq $0, (%rsp)
    jle .Ldone
    movq 8(%rsp), %r11
    leaq (%rbx,%r11,8), %rdi     # p
    movq %r11, %rsi
    shlq $4, %rsi
    addq %rbx, %rsi              # q
    call .Lapply
    movq 8(%rsp), %r11
    leaq (%rbx,%r11,8), %rdx     # p
    movq %r11, %rcx
    shlq $4, %rcx
    addq %rbx, %rcx              # q
    xorps %xmm4, %xmm4
    xorl %eax, %eax
.Lpq:
    movsd (%rdx,%rax,8), %xmm0
    mulsd (%rcx,%rax,8), %xmm0
    addsd %xmm0, %xmm4
    incq %rax
    cmpq %r11, %rax
    jb .Lpq
    movapd %xmm8, %xmm5
    divsd %xmm4, %xmm5           # alpha
    xorps %xmm6, %xmm6
    xorl %eax, %eax
.Lp2:
    movsd (%rdx,%rax,8), %xmm0
    mulsd %xmm5, %xmm0
    addsd (%rbp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    movsd (%rcx,%rax,8), %xmm1
    mulsd %xmm5, %xmm1
    movsd (%rbx,%rax,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rbx,%rax,8)
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm6
    incq %rax
    cmpq %r11, %rax
    jb .Lp2
    movapd %xmm6, %xmm7
    divsd %xmm8, %xmm7           # beta
    xorl %eax, %eax
.Lp3:
    movsd (%rdx,%rax,8), %xmm0
    mulsd %xmm7, %xmm0
    addsd (%rbx,%rax,8), %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    incq %rax
    cmpq %r11, %rax
    jb .Lp3
    movapd %xmm6, %xmm8
    decq (%rsp)
    jmp .Lmain
.Ldone:
    movapd %xmm8, %xmm0
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# local helper: out(rsi) = A(u in rdi); uses r12=nx r13=ny r14=nz r15=ny*nz
.Lapply:
    movl $6, %eax
    cvtsi2sd %eax, %xmm3
    xorl %r8d, %r8d
.LAi:
    xorl %r9d, %r9d
.LAj:
    xorl %r10d, %r10d
.LAk:
    movsd (%rdi), %xmm0
    mulsd %xmm3, %xmm0
    testq %r10, %r10
    jz 1f
    subsd -8(%rdi), %xmm0
1:  leaq 1(%r10), %rax
    cmpq %r14, %rax
    jae 2f
    subsd 8(%rdi), %xmm0
2:  testq %r9, %r9
    jz 3f
    movq %r14, %rax
    negq %rax
    subsd (%rdi,%rax,8), %xmm0
3:  leaq 1(%r9), %rax
    cmpq %r13, %rax
    jae 4f
    subsd (%rdi,%r14,8), %xmm0
4:  testq %r8, %r8
    jz 5f
    movq %r15, %rax
    negq %rax
    subsd (%rdi,%rax,8), %xmm0
5:  leaq 1(%r8), %rax
    cmpq %r12, %rax
    jae 6f
    subsd (%rdi,%r15,8), %xmm0
6:  movsd %xmm0, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    incq %r10
    cmpq %r14, %r10
    jb .LAk
    incq %r9
    cmpq %r13, %r9
    jb .LAj
    incq %r8
    cmpq %r12, %r8
    jb .LAi
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
