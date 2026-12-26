    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq %rdi, %r12
    shlq $3, %r12            # m*8
    movq %rsi, %r13
    shlq $3, %r13            # n*8
    movq %rcx, %r14          # row i of B
    leaq (%rdx,%r12), %r15   # &A[(i+1)*m + i], i=0
    vbroadcastsd %xmm0, %ymm3
    xorq %r8, %r8            # i
.Li_loop:
    movq %rdi, %r10
    subq %r8, %r10
    decq %r10                # cnt = m-i-1
    xorq %r9, %r9            # j
.Lj4:
    leaq 4(%r9), %rax
    cmpq %rsi, %rax
    jg .Lj1
    vmovupd (%r14,%r9,8), %ymm1
    movq %r15, %r11
    leaq (%r14,%r13), %rax
    leaq (%rax,%r9,8), %rax
    movq %r10, %rbx
.Lk4:
    testq %rbx, %rbx
    jz .Lk4done
    vbroadcastsd (%r11), %ymm2
    vmulpd (%rax), %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq %r12, %r11
    addq %r13, %rax
    decq %rbx
    jmp .Lk4
.Lk4done:
    vmulpd %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r9,8)
    addq $4, %r9
    jmp .Lj4
.Lj1:
    cmpq %rsi, %r9
    jge .Lj_done
    vmovsd (%r14,%r9,8), %xmm1
    movq %r15, %r11
    leaq (%r14,%r13), %rax
    leaq (%rax,%r9,8), %rax
    movq %r10, %rbx
.Lk1:
    testq %rbx, %rbx
    jz .Lk1done
    vmovsd (%r11), %xmm2
    vmulsd (%rax), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq %r12, %r11
    addq %r13, %rax
    decq %rbx
    jmp .Lk1
.Lk1done:
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%r9,8)
    incq %r9
    jmp .Lj1
.Lj_done:
    addq %r13, %r14
    leaq 8(%r15,%r12), %r15
    incq %r8
    cmpq %rdi, %r8
    jl .Li_loop
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
