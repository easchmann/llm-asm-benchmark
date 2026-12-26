.text
.globl trmm
trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    cmpq $1, %rdi
    jl .Ldone
    cmpq $1, %rsi
    jl .Ldone

    movsd %xmm0, %xmm15

    movq %rdi, %r15
    movq %rsi, %r14
    movq %rcx, %r13
    movq %r8, %r12

    movq %r15, %r10
    shlq $3, %r10
    movq %r14, %r11
    shlq $3, %r11

    decq %r15

.Lrow_loop:
    cmpq $0, %r15
    js .Ldone

    movq %r15, %rax
    imulq %r11, %rax
    leaq (%r12, %rax), %rbp

    leaq (%rbp, %r11), %r8

    movq %r15, %rax
    incq %rax
    imulq %r10, %rax
    leaq (%rax, %r15, 8), %rdx
    addq %r13, %rdx

    movq %r10, %r9
    shrq $3, %r9
    decq %r9
    subq %r15, %r9

    xorl %r1d, %r1d

    cmpq $8, %r14
    jl .Lscalar_loop

.Lavx_loop:
    movq %r14, %rax
    subq %r1, %rax
    cmpq $8, %rax
    jl .Lscalar_loop

    leaq (%rbp, %r1, 8), %rax
    vmovupd (%rax), %ymm5
    vmovupd 32(%rax), %ymm6

    leaq (%r8, %r1, 8), %rsi
    movq %rdx, %rdi
    movq %r9, %rbx

.Lavx_k:
    testq %rbx, %rbx
    jz .Lavx_k_done

    vbroadcastsd (%rdi), %ymm7
    vfmadd231pd (%rsi), %ymm7, %ymm5
    vfmadd231pd 32(%rsi), %ymm7, %ymm6

    addq %r11, %rsi
    addq %r10, %rdi
    decq %rbx
    jmp .Lavx_k

.Lavx_k_done:
    vbroadcastsd %xmm15, %ymm14
    vmulpd %ymm14, %ymm5, %ymm5
    vmulpd %ymm14, %ymm6, %ymm6

    vmovupd %ymm5, (%rax)
    vmovupd %ymm6, 32(%rax)

    addq $8, %r1
    jmp .Lavx_loop

.Lscalar_loop:
    cmpq %r14, %r1
    jge .Lrow_end

    leaq (%rbp, %r1, 8), %rax
    movsd (%rax), %xmm5

    leaq (%r8, %r1, 8), %rsi
    movq %rdx, %rdi
    movq %r9, %rbx

.Lscalar_k:
    testq %rbx, %rbx
    jz .Lscalar_k_done

    movsd (%rdi), %xmm7
    mulsd (%rsi), %xmm7
    addsd %xmm7, %xmm5

    addq %r11, %rsi
    addq %r10, %rdi
    decq %rbx
    jmp .Lscalar_k

.Lscalar_k_done:
    mulsd %xmm15, %xmm5
    movsd %xmm5, (%rax)

    incq %r1
    jmp .Lscalar_loop

.Lrow_end:
    decq %r15
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
