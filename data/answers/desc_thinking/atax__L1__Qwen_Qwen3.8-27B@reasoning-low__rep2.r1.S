    .text
    .globl atax
    .type atax, @function

atax:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12    # m
    mov %rsi, %r13    # n
    mov %rdx, %r14    # A
    mov %rcx, %r15    # x
    # r8 = y (base), r9 = tmp (base)

    # ===== Phase 1: Zero y (n doubles) =====
    vpxor %ymm0, %ymm0, %ymm0
    movq %r8, %r10
    movq %r13, %rax
    shrq $2, %rax
    movq %rax, %rcx
    jz .Lzt
.Lzv:
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    decq %rcx
    jne .Lzv
.Lzt:
    movq %r13, %rax
    andq $3, %rax
    je .Lzd
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %rax
    je .Lzd
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %rax
    je .Lzd
    vmovsd %xmm0, (%r10)
.Lzd:

    # ===== Phase 2: tmp[i] = dot(A[i], x) =====
    xorq %rax, %rax
.Lp2:
    cmpq %r12, %rax
    je .Lp2d
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r14,%rcx,8), %r11   # r11 = &A[i*n]
    movq %r15, %r10             # r10 = &x[0]
    vpxor %ymm0, %ymm0, %ymm0
    movq %r13, %rcx
    shrq $2, %rcx
    jz .Lp2t
.Lp2l:
    vmovupd (%r11), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r11
    addq $32, %r10
    decq %rcx
    jne .Lp2l
.Lp2t:
    # Tail: accumulate scalar products into xmm3, then merge into ymm0
    vpxor %xmm3, %xmm3, %xmm3
    movq %r13, %rcx
    andq $3, %rcx
    je .Lp2h
    vmovsd (%r11), %xmm1
    vmovsd (%r10), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    addq $8, %r11
    addq $8, %r10
    decq %rcx
    je .Lp2h
    vmovsd (%r11), %xmm1
    vmovsd (%r10), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    addq $8, %r11
    addq $8, %r10
    decq %rcx
    je .Lp2h
    vmovsd (%r11), %xmm1
    vmovsd (%r10), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
.Lp2h:
    # Merge tail into ymm0: add tail sum to first element
    vpxor %ymm1, %ymm1, %ymm1
    vmovsd %xmm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Store result
    movq %rax, %rcx
    salq $3, %rcx
    vmovsd %xmm0, (%r9,%rcx)
    incq %rax
    jmp .Lp2
.Lp2d:

    # ===== Phase 3: y[j] += A[i][j] * tmp[i] =====
    xorq %rax, %rax
.Lp3:
    cmpq %r12, %rax
    je .Lp3d
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r14,%rcx,8), %r11   # r11 = &A[i*n]
    movq %r8, %r10             # r10 = &y[0]
    movq %rax, %rcx
    salq $3, %rcx
    vmovsd (%r9,%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq %r13, %rcx
    shrq $2, %rcx
    jz .Lp3t
.Lp3l:
    vmovupd (%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r10), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    addq $32, %r11
    addq $32, %r10
    decq %rcx
    jne .Lp3l
.Lp3t:
    movq %r13, %rcx
    andq $3, %rcx
    je .Lp3n
    vmulsd (%r11), %xmm0, %xmm1
    vmovsd (%r10), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    addq $8, %r11
    addq $8, %r10
    decq %rcx
    je .Lp3n
    vmulsd (%r11), %xmm0, %xmm1
    vmovsd (%r10), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    addq $8, %r11
    addq $8, %r10
    decq %rcx
    je .Lp3n
    vmulsd (%r11), %xmm0, %xmm1
    vmovsd (%r10), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
.Lp3n:
    incq %rax
    jmp .Lp3
.Lp3d:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
