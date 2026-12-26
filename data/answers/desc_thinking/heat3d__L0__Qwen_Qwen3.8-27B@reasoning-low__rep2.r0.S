.globl heat3d
.type heat3d, @function
.text

heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r8
    push %r9
    push %r10
    push %r11

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov %rdi, %r15
    mov %rsi, %r12
    mov %rdx, %r13
    mov %rcx, %r14

    # stride_i = n*n*8
    mov %r12, %rax
    mul %r12
    shl $3, %rax
    mov %rax, %r8

    # stride_j = n*8
    mov %r12, %rax
    shl $3, %rax
    mov %rax, %r9

    # rbx = n-2
    mov %r12, %rbx
    sub $2, %rbx

    # ymm0 = 0.125, ymm1 = 0.25
    movabs $0x3FC0000000000000, %rax
    vmovsd %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0
    movabs $0x3FCA000000000000, %rax
    vmovsd %rax, %xmm0
    vbroadcastsd %xmm0, %ymm1

.t_loop:
    # ===== Half-step 1: B[i,j,k] = f(A) =====
    mov %r13, %r10
    mov %r14, %r11
    mov %r10, %rsi
    add %r8, %rsi
    add %r9, %rsi
    mov %r11, %rdi
    add %r8, %rdi
    add %r9, %rdi
    mov %rbx, %rax
.i1:
    mov %rbx, %rcx
.j1:
    mov %rbx, %rdx
    shr $2, %rdx
    lea 8(%rsi), %rsi
    lea 8(%rdi), %rdi
    test %rdx, %rdx
    jz .ks1
.kv1:
    vmovupd 0(%rsi), %ymm2
    vmovupd -8(%rsi), %ymm3
    vmovupd 8(%rsi), %ymm4
    vmovupd %r8(%rsi), %ymm5
    vmovupd -%r8(%rsi), %ymm6
    vmovupd %r9(%rsi), %ymm7
    vmovupd -%r9(%rsi), %ymm8
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm5, %ymm3, %ymm3
    vaddpd %ymm7, %ymm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 0(%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rdx
    jne .kv1
.ks1:
    mov %rbx, %rax
    and $3, %rax
    test %rax, %rax
    jz .jn1
.ksl1:
    movsd 0(%rsi), %xmm2
    movsd -8(%rsi), %xmm3
    movsd 8(%rsi), %xmm4
    movsd %r8(%rsi), %xmm5
    movsd -%r8(%rsi), %xmm6
    movsd %r9(%rsi), %xmm7
    movsd -%r9(%rsi), %xmm8
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm8, %xmm7
    addsd %xmm5, %xmm3
    addsd %xmm7, %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, 0(%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rax
    jne .ksl1
    vzeroupper
.jn1:
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jne .j1
    add %r9, %rsi
    add %r9, %rsi
    add %r9, %rdi
    add %r9, %rdi
    dec %rax
    jne .i1

    # ===== Half-step 2: A[i,j,k] = f(B) =====
    mov %r14, %r10
    mov %r13, %r11
    mov %r10, %rsi
    add %r8, %rsi
    add %r9, %rsi
    mov %r11, %rdi
    add %r8, %rdi
    add %r9, %rdi
    mov %rbx, %rax
.i2:
    mov %rbx, %rcx
.j2:
    mov %rbx, %rdx
    shr $2, %rdx
    lea 8(%rsi), %rsi
    lea 8(%rdi), %rdi
    test %rdx, %rdx
    jz .ks2
.kv2:
    vmovupd 0(%rsi), %ymm2
    vmovupd -8(%rsi), %ymm3
    vmovupd 8(%rsi), %ymm4
    vmovupd %r8(%rsi), %ymm5
    vmovupd -%r8(%rsi), %ymm6
    vmovupd %r9(%rsi), %ymm7
    vmovupd -%r9(%rsi), %ymm8
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm5, %ymm3, %ymm3
    vaddpd %ymm7, %ymm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 0(%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rdx
    jne .kv2
.ks2:
    mov %rbx, %rax
    and $3, %rax
    test %rax, %rax
    jz .jn2
.ksl2:
    movsd 0(%rsi), %xmm2
    movsd -8(%rsi), %xmm3
    movsd 8(%rsi), %xmm4
    movsd %r8(%rsi), %xmm5
    movsd -%r8(%rsi), %xmm6
    movsd %r9(%rsi), %xmm7
    movsd -%r9(%rsi), %xmm8
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm8, %xmm7
    addsd %xmm5, %xmm3
    addsd %xmm7, %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, 0(%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rax
    jne .ksl2
    vzeroupper
.jn2:
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jne .j2
    add %r9, %rsi
    add %r9, %rsi
    add %r9, %rdi
    add %r9, %rdi
    dec %rax
    jne .i2

    dec %r15
    jne .t_loop

    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size heat3d, .-heat3d
