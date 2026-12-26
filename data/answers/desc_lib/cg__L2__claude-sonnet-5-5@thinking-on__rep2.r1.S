    .text
    .globl cg
    .type cg, @function

# helper: rdi=nx, rsi=ny, rdx=nz, rcx=src, r8=dst  (dst = A*src)
# clobbers rax, r9-r11, xmm0, xmm2
.Lmtv:
    pushq %rbx
    pushq %r12
    movq %rsi, %r12
    imulq %rdx, %r12            # plane = ny*nz
    movq $0x4018000000000000, %rbx
    movq %rbx, %xmm2            # 6.0
    xorq %r9, %r9
    xorq %rax, %rax
.Lmi:
    xorq %r10, %r10
.Lmj:
    xorq %r11, %r11
.Lmk:
    movsd (%rcx,%rax,8), %xmm0
    mulsd %xmm2, %xmm0
    testq %r11, %r11
    jz 1f
    subsd -8(%rcx,%rax,8), %xmm0
1:  leaq 1(%r11), %rbx
    cmpq %rdx, %rbx
    jge 2f
    subsd 8(%rcx,%rax,8), %xmm0
2:  testq %r10, %r10
    jz 3f
    movq %rax, %rbx
    subq %rdx, %rbx
    subsd (%rcx,%rbx,8), %xmm0
3:  leaq 1(%r10), %rbx
    cmpq %rsi, %rbx
    jge 4f
    leaq (%rax,%rdx), %rbx
    subsd (%rcx,%rbx,8), %xmm0
4:  testq %r9, %r9
    jz 5f
    movq %rax, %rbx
    subq %r12, %rbx
    subsd (%rcx,%rbx,8), %xmm0
5:  leaq 1(%r9), %rbx
    cmpq %rdi, %rbx
    jge 6f
    leaq (%rax,%r12), %rbx
    subsd (%rcx,%rbx,8), %xmm0
6:  movsd %xmm0, (%r8,%rax,8)
    incq %rax
    incq %r11
    cmpq %rdx, %r11
    jl .Lmk
    incq %r10
    cmpq %rsi, %r10
    jl .Lmj
    incq %r9
    cmpq %rdi, %r9
    jl .Lmi
    popq %r12
    popq %rbx
    ret

cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8, 32(%rsp)
    movq %r9, 40(%rsp)
    movq 120(%rsp), %rax        # work (7th arg on stack)
    movq %rax, 48(%rsp)
    movq %rdi, %r12
    imulq %rsi, %r12
    imulq %rdx, %r12            # N
    movq %rax, %r13             # r
    leaq (%r13,%r12,8), %r14    # p
    leaq (%r14,%r12,8), %r15    # Ap
    movq 24(%rsp), %rbx         # iters
    # Ap = A x
    movq 0(%rsp), %rdi
    movq 8(%rsp), %rsi
    movq 16(%rsp), %rdx
    movq 40(%rsp), %rcx
    movq %r15, %r8
    call .Lmtv
    movq 32(%rsp), %rbp         # b
    xorpd %xmm8, %xmm8
    xorq %rax, %rax
.Linit:
    cmpq %r12, %rax
    jge .Linit_done
    movsd (%rbp,%rax,8), %xmm0
    subsd (%r15,%rax,8), %xmm0
    movsd %xmm0, (%r13,%rax,8)
    movsd %xmm0, (%r14,%rax,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm8
    incq %rax
    jmp .Linit
.Linit_done:
    movq 40(%rsp), %rbp         # x
.Liter:
    testq %rbx, %rbx
    jle .Ldone
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm8
    jne .Lgo
    jp .Lgo
    jmp .Ldone
.Lgo:
    movq 0(%rsp), %rdi
    movq 8(%rsp), %rsi
    movq 16(%rsp), %rdx
    movq %r14, %rcx
    movq %r15, %r8
    call .Lmtv
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.Ldot:
    cmpq %r12, %rax
    jge 1f
    movsd (%r14,%rax,8), %xmm1
    mulsd (%r15,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Ldot
1:  movapd %xmm8, %xmm9
    divsd %xmm0, %xmm9          # alpha
    xorpd %xmm10, %xmm10
    xorq %rax, %rax
.Lupd:
    cmpq %r12, %rax
    jge 2f
    movsd (%r14,%rax,8), %xmm1
    mulsd %xmm9, %xmm1
    addsd (%rbp,%rax,8), %xmm1
    movsd %xmm1, (%rbp,%rax,8)
    movsd (%r15,%rax,8), %xmm2
    mulsd %xmm9, %xmm2
    movsd (%r13,%rax,8), %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r13,%rax,8)
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm10
    incq %rax
    jmp .Lupd
2:  movapd %xmm10, %xmm11
    divsd %xmm8, %xmm11         # beta
    xorq %rax, %rax
.Lpp:
    cmpq %r12, %rax
    jge 3f
    movsd (%r14,%rax,8), %xmm1
    mulsd %xmm11, %xmm1
    addsd (%r13,%rax,8), %xmm1
    movsd %xmm1, (%r14,%rax,8)
    incq %rax
    jmp .Lpp
3:  movapd %xmm10, %xmm8
    decq %rbx
    jmp .Liter
.Ldone:
    movapd %xmm8, %xmm0
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
