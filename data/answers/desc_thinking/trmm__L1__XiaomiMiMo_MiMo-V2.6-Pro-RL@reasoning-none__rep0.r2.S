    .text
    .globl trmm
trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13
    movq %rsi, %r14
    movq %rcx, %r12

    leaq (,%r14,8), %r15
    leaq (,%r13,8), %rbp

    xorl %ebx, %ebx
.Li:
    cmpq %r13, %rbx
    jge .Ldone

    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r8,%rax), %r10

    leaq 1(%rbx), %rax
    imulq %rbp, %rax
    leaq (%rax,%rbx,8), %rax
    leaq (%r12,%rax), %r9

    leaq 1(%rbx), %rax
    imulq %r15, %rax
    leaq (%r8,%rax), %rdi

    movq %r13, %rsi
    subq %rbx, %rsi
    decq %rsi

    xorl %r11d, %r11d
.Lj:
    movq %r14, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jb .Ltail

    vmovupd (%r10,%r11,8), %ymm0
    leaq (%rdi,%r11,8), %rcx
    movq %r9, %rdx
    movq %rsi, %rax
    testq %rax, %rax
    jle .Lk4done
.Lk4:
    vbroadcastsd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq %rbp, %rdx
    addq %r15, %rcx
    decq %rax
    jnz .Lk4
.Lk4done:
    vbroadcastsd %xmm0, %ymm3
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r11,8)
    addq $4, %r11
    jmp .Lj

.Ltail:
    testq %rax, %rax
    jz .Lnext_i
.Lts:
    movsd (%r10,%r11,8), %xmm4
    leaq (%rdi,%r11,8), %rcx
    movq %r9, %rdx
    movq %rsi, %rax
    testq %rax, %rax
    jle .Lts_done
.Ltks:
    movsd (%rdx), %xmm5
    mulsd (%rcx), %xmm5
    addsd %xmm5, %xmm4
    addq %rbp, %rdx
    addq %r15, %rcx
    decq %rax
    jnz .Ltks
.Lts_done:
    mulsd %xmm0, %xmm4
    movsd %xmm4, (%r10,%r11,8)
    incq %r11
    jmp .Lj

.Lnext_i:
    incq %rbx
    jmp .Li

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
