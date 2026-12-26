    .text
    .globl mm3
    .type mm3,@function

# mulmat: rdi=M, rsi=N, rdx=K, rcx=out(MxN), r8=X(MxK), r9=Y(KxN)
mulmat:
    pushq %rbx
    pushq %r12
    leaq  (,%rsi,8), %r12
.Lmi:
    xorl  %eax, %eax
    vxorps %xmm1, %xmm1, %xmm1
.Lmz:
    vmovsd %xmm1, (%rcx,%rax,8)
    incq  %rax
    cmpq  %rsi, %rax
    jl    .Lmz
    movq  %r9, %rbx
    movq  %rdx, %r11
.Lmk:
    vbroadcastsd (%r8), %ymm0
    addq  $8, %r8
    xorl  %eax, %eax
.Lj4:
    leaq  4(%rax), %r10
    cmpq  %rsi, %r10
    jg    .Ljt
    vmovupd (%rbx,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq  $4, %rax
    jmp   .Lj4
.Ljt:
    cmpq  %rsi, %rax
    jge   .Ljd
    vmovsd (%rbx,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%rax,8)
    incq  %rax
    jmp   .Ljt
.Ljd:
    addq  %r12, %rbx
    decq  %r11
    jnz   .Lmk
    addq  %r12, %rcx
    decq  %rdi
    jnz   .Lmi
    vzeroupper
    popq  %r12
    popq  %rbx
    ret

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq  %rdi, %r13        # ni
    movq  %rsi, %r14        # nj
    movq  %rcx, %r15        # nl
    movq  %r8, %rbp         # nm
    movq  %r9, %r12         # E
    # call1: E = A*B
    movq  %r12, %rcx
    movq  56(%rsp), %r8
    movq  64(%rsp), %r9
    call  mulmat
    # call2: F = C*D  (M=nj, N=nl, K=nm)
    movq  %r14, %rdi
    movq  %r15, %rsi
    movq  %rbp, %rdx
    movq  72(%rsp), %rcx
    movq  80(%rsp), %r8
    movq  88(%rsp), %r9
    call  mulmat
    # call3: G = E*F  (M=ni, N=nl, K=nj)
    movq  %r13, %rdi
    movq  %r15, %rsi
    movq  %r14, %rdx
    movq  96(%rsp), %rcx
    movq  %r12, %r8
    movq  72(%rsp), %r9
    call  mulmat
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
