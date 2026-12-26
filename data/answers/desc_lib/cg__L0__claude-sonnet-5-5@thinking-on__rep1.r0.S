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
    subq $56, %rsp
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rdi, %r12
    imulq %rsi, %r12
    imulq %rdx, %r12            # n
    movq %rcx, %rbx             # iters
    movq %r8, %r13              # b
    movq %r9, %r14              # x
    movq 112(%rsp), %rbp        # r = work
    leaq (%rbp,%r12,8), %r15    # p
    leaq (%r15,%r12,8), %rax
    movq %rax, 40(%rsp)         # q

    movq %r14, %rdi
    movq %rax, %rsi
    movq 0(%rsp), %rdx
    movq 8(%rsp), %rcx
    movq 16(%rsp), %r8
    call .Lapply

    movq 40(%rsp), %rcx
    xorq %rax, %rax
.Linit:
    movsd (%r13,%rax,8), %xmm0
    subsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jl .Linit

    movq %r12, %rdi
    movq %rbp, %rsi
    movq %rbp, %rdx
    call .Ldot
    movsd %xmm0, 24(%rsp)

.Lloop:
    testq %rbx, %rbx
    jz .Ldone
    movq %r15, %rdi
    movq 40(%rsp), %rsi
    movq 0(%rsp), %rdx
    movq 8(%rsp), %rcx
    movq 16(%rsp), %r8
    call .Lapply

    movq %r12, %rdi
    movq %r15, %rsi
    movq 40(%rsp), %rdx
    call .Ldot
    movsd 24(%rsp), %xmm1
    divsd %xmm0, %xmm1          # alpha
    movq 40(%rsp), %rcx
    xorq %rax, %rax
.Lupd:
    movsd (%r15,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%r14,%rax,8), %xmm2
    movsd %xmm2, (%r14,%rax,8)
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd (%rbp,%rax,8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%rbp,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jl .Lupd

    movq %r12, %rdi
    movq %rbp, %rsi
    movq %rbp, %rdx
    call .Ldot
    movapd %xmm0, %xmm1
    divsd 24(%rsp), %xmm1       # beta
    movsd %xmm0, 24(%rsp)
    xorq %rax, %rax
.Lpupd:
    movsd (%r15,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%rbp,%rax,8), %xmm2
    movsd %xmm2, (%r15,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jl .Lpupd

    decq %rbx
    jmp .Lloop

.Ldone:
    movsd 24(%rsp), %xmm0
    addq $56, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# xmm0 = sum a[i]*b[i]; rdi=n, rsi=a, rdx=b
.Ldot:
    pxor %xmm0, %xmm0
    xorq %rax, %rax
    testq %rdi, %rdi
    jle 2f
1:
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    cmpq %rdi, %rax
    jl 1b
2:
    ret

# rdi=u, rsi=v, rdx=nx, rcx=ny, r8=nz
.Lapply:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rcx, %r9
    imulq %r8, %r9              # plane stride
    leaq -1(%rdx), %r12
    leaq -1(%rcx), %r13
    leaq -1(%r8), %r14
    xorq %r10, %r10
    xorq %rbx, %rbx
.Lai:
    xorq %rbp, %rbp
.Laj:
    xorq %r11, %r11
.Lak:
    movsd (%rdi,%r10,8), %xmm0
    mulsd .LC6(%rip), %xmm0
    testq %rbx, %rbx
    jz 1f
    movq %r10, %rax
    subq %r9, %rax
    subsd (%rdi,%rax,8), %xmm0
1:
    cmpq %r12, %rbx
    jge 2f
    leaq (%r10,%r9), %rax
    subsd (%rdi,%rax,8), %xmm0
2:
    testq %rbp, %rbp
    jz 3f
    movq %r10, %rax
    subq %r8, %rax
    subsd (%rdi,%rax,8), %xmm0
3:
    cmpq %r13, %rbp
    jge 4f
    leaq (%r10,%r8), %rax
    subsd (%rdi,%rax,8), %xmm0
4:
    testq %r11, %r11
    jz 5f
    subsd -8(%rdi,%r10,8), %xmm0
5:
    cmpq %r14, %r11
    jge 6f
    subsd 8(%rdi,%r10,8), %xmm0
6:
    movsd %xmm0, (%rsi,%r10,8)
    incq %r10
    incq %r11
    cmpq %r8, %r11
    jl .Lak
    incq %rbp
    cmpq %rcx, %rbp
    jl .Laj
    incq %rbx
    cmpq %rdx, %rbx
    jl .Lai
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 8
.LC6:
    .double 6.0
    .section .note.GNU-stack,"",@progbits
