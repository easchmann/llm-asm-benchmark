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

    # rbx = n-2 (number of interior elements per dimension)
    mov %r12, %rbx
    sub $2, %rbx

    # r11 = delta for i advancement = stride_i - (n-2)*stride_j = 16n
    mov %rbx, %rax
    imul %r9, %rax
    mov %r8, %r11
    sub %rax, %r11

    # ymm0 = 0.125, ymm1 = 0.25
    movabs $0x3FC0000000000000, %rax
    vmovq %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0
    movabs $0x3FD0000000000000, %rax
    vmovq %rax, %xmm0
    vbroadcastsd %xmm0, %ymm1

.t_loop:
    # ===== Half-step 1: B[i,j,k] = f(A) =====
    mov %r13, %rsi
    add %r8, %rsi
    add %r9, %rsi
    add $8, %rsi

    mov %r14, %rdi
    add %r8, %rdi
    add %r9, %rdi
    add $8, %rdi

    mov %rbx, %rax
.i1:
    mov %rbx, %rcx
.j1:
    mov %rbx, %rdx
    shr $2, %rdx

    test %rdx, %rdx
    jz .ks1

.kv1:
    vmovupd (%rsi), %ymm2
    vmovupd -8(%rsi), %ymm3
    vmovupd 8(%rsi), %ymm4
    mov %rsi, %r10
    add %r8, %r10
    vmovupd (%r10), %ymm5
    mov %rsi, %r10
    sub %r8, %r10
    vmovupd (%r10), %ymm6
    mov %rsi, %r10
    add %r9, %r10
    vmovupd (%r10), %ymm7
    mov %rsi, %r10
    sub %r9, %r10
    vmovupd (%r10), %ymm8

    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm5, %ymm3, %ymm3
    vaddpd %ymm7, %ymm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3

    vmovupd %ymm3, (%rdi)

    add $32, %rsi
    add $32, %rdi
    dec %rdx
    jne .kv1

    vzeroupper

.ks1:
    mov %rbx, %rbp
    and $3, %rbp
    test %rbp, %rbp
    jz .jn1

.ksl1:
    movsd (%rsi), %xmm2
    movsd -8(%rsi), %xmm3
    movsd 8(%rsi), %xmm4
    mov %rsi, %r10
    add %r8, %r10
    movsd (%r10), %xmm5
    mov %rsi, %r10
    sub %r8, %r10
    movsd (%r10), %xmm6
    mov %rsi, %r10
    add %r9, %r10
    movsd (%r10), %xmm7
    mov %rsi, %r10
    sub %r9, %r10
    movsd (%r10), %xmm8

    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm8, %xmm7
    addsd %xmm5, %xmm3
    addsd %xmm7, %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdi)

    add $8, %rsi
    add $8, %rdi
    dec %rbp
    jne .ksl1

.jn1:
    # Advance from A[i,j,n-2+1] to A[i,j+1,1]: delta = 2 elements = 16 bytes
    add $16, %rsi
    add $16, %rdi
    dec %rcx
    jne .j1

    add %r11, %rsi
    add %r11, %rdi
    dec %rax
    jne .i1

    # ===== Half-step 2: A[i,j,k] = f(B) =====
    mov %r14, %rsi
    add %r8, %rsi
    add %r9, %rsi
    add $8, %rsi

    mov %r13, %rdi
    add %r8, %rdi
    add %r9, %rdi
    add $8, %rdi

    mov %rbx, %rax
.i2:
    mov %rbx, %rcx
.j2:
    mov %rbx, %rdx
    shr $2, %rdx

    test %rdx, %rdx
    jz .ks2

.kv2:
    vmovupd (%rsi), %ymm2
    vmovupd -8(%rsi), %ymm3
    vmovupd 8(%rsi), %ymm4
    mov %rsi, %r10
    add %r8, %r10
    vmovupd (%r10), %ymm5
    mov %rsi, %r10
    sub %r8, %r10
    vmovupd (%r10), %ymm6
    mov %rsi, %r10
    add %r9, %r10
    vmovupd (%r10), %ymm7
    mov %rsi, %r10
    sub %r9, %r10
    vmovupd (%r10), %ymm8

    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm5, %ymm3, %ymm3
    vaddpd %ymm7, %ymm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3

    vmovupd %ymm3, (%rdi)

    add $32, %rsi
    add $32, %rdi
    dec %rdx
    jne .kv2

    vzeroupper

.ks2:
    mov %rbx, %rbp
    and $3, %rbp
    test %rbp, %rbp
    jz .jn2

.ksl2:
    movsd (%rsi), %xmm2
    movsd -8(%rsi), %xmm3
    movsd 8(%rsi), %xmm4
    mov %rsi, %r10
    add %r8, %r10
    movsd (%r10), %xmm5
    mov %rsi, %r10
    sub %r8, %r10
    movsd (%r10), %xmm6
    mov %rsi, %r10
    add %r9, %r10
    movsd (%r10), %xmm7
    mov %rsi, %r10
    sub %r9, %r10
    movsd (%r10), %xmm8

    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm8, %xmm7
    addsd %xmm5, %xmm3
    addsd %xmm7, %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdi)

    add $8, %rsi
    add $8, %rdi
    dec %rbp
    jne .ksl2

.jn2:
    # Advance from B[i,j,n-2+1] to B[i,j+1,1]: delta = 2 elements = 16 bytes
    add $16, %rsi
    add $16, %rdi
    dec %rcx
    jne .j2

    add %r11, %rsi
    add %r11, %rdi
    dec %rax
    jne .i2

    dec %r15
    jne .t_loop

    vzeroupper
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
