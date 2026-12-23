    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # rdi = m, rsi = n, rdx = A, rcx = B
    # xmm0 = alpha

    vbroadcastsd %xmm0, %ymm0

    # r12 = n rounded down to multiple of 4
    movq %rsi, %r12
    andq $-4, %r12

    # Save B and A in callee-saved registers
    movq %rcx, %r13     # B
    movq %rdx, %r14     # A

    xorl %r9d, %r9d     # i = 0

.Lrow_loop:
    cmpq %rdi, %r9
    jge .Ldone

    # r8 = B + 8 * n * i
    movq %r13, %r8
    movq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r8

    # k = i+1
    leaq 1(%r9), %r11

.Lk_loop:
    cmpq %rdi, %r11
    jge .Lscaling

    # A[k][i] address: A + 8*(k*m + i)
    movq %r14, %rax
    movq %r11, %rcx
    imulq %rdi, %rcx
    addq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rax

    vbroadcastsd (%rax), %ymm2

    # r10 = B + 8 * n * k
    movq %r13, %r10
    movq %r11, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r10

    # vector part
    xorl %ebx, %ebx
.Lvector_j:
    cmpq %r12, %rbx
    jge .Lscalar_j

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq $4, %rbx
    jmp .Lvector_j

.Lscalar_j:
    cmpq %rsi, %rbx
    jge .Ldone_k

    movq (%r8,%rbx,8), %xmm3
    movq (%r10,%rbx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    movq %xmm3, (%r8,%rbx,8)

    incq %rbx
    jmp .Lscalar_j

.Ldone_k:
    incq %r11
    jmp .Lk_loop

.Lscaling:
    xorl %ebx, %ebx
.Lscale_vec:
    cmpq %r12, %rbx
    jge .Lscale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq $4, %rbx
    jmp .Lscale_vec

.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lnext_row

    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)

    incq %rbx
    jmp .Lscale_scalar

.Lnext_row:
    incq %r9
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
