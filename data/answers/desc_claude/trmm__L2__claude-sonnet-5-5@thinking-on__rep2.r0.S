.text
.globl trmm
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    movq %rdi, %rbx
    shlq $3, %rbx            # A row stride bytes
    movq %rsi, %r12
    shlq $3, %r12            # B row stride bytes
    vbroadcastsd %xmm0, %ymm4
    movq %rcx, %r14          # &B[i*n]
    leaq (%rdx,%rbx), %r13   # &A[(i+1)*m + 0]
    xorl %r8d, %r8d          # i
.Li:
    xorl %r9d, %r9d          # j
.Lj4:
    leaq 4(%r9), %rax
    cmpq %rsi, %rax
    ja .Ljs
    vmovupd (%r14,%r9,8), %ymm1
    leaq (%r14,%r12), %rax
    leaq (%rax,%r9,8), %rax
    movq %r13, %r11
    movq %rdi, %r10
    subq %r8, %r10
    decq %r10
    jle .Lv_done
.Lvk:
    vbroadcastsd (%r11), %ymm2
    vmulpd (%rax), %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq %r12, %rax
    addq %rbx, %r11
    decq %r10
    jnz .Lvk
.Lv_done:
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r9,8)
    addq $4, %r9
    jmp .Lj4
.Ljs:
    cmpq %rsi, %r9
    jae .Lnexti
    vmovsd (%r14,%r9,8), %xmm1
    leaq (%r14,%r12), %rax
    leaq (%rax,%r9,8), %rax
    movq %r13, %r11
    movq %rdi, %r10
    subq %r8, %r10
    decq %r10
    jle .Ls_done
.Lsk:
    vmovsd (%r11), %xmm2
    vmulsd (%rax), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq %r12, %rax
    addq %rbx, %r11
    decq %r10
    jnz .Lsk
.Ls_done:
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%r9,8)
    incq %r9
    jmp .Ljs
.Lnexti:
    addq %r12, %r14
    leaq 8(%r13,%rbx), %r13
    incq %r8
    cmpq %rdi, %r8
    jb .Li
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
