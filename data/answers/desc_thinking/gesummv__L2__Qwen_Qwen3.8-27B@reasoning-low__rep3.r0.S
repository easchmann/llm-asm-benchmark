.text
.globl gesummv
.type gesummv, @function

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    sub $16, %rsp

    movsd %xmm0, (%rsp)       # save alpha
    movsd %xmm1, 8(%rsp)      # save beta

    mov %rdi, %r12             # r12 = n
    mov %rsi, %r13             # r13 = A
    mov %rdx, %r14             # r14 = B
    mov %rcx, %r15             # r15 = tmp
    mov %r8, %r10              # r10 = x
    mov %r9, %r11              # r11 = y

    # ============ Phase 1: tmp = A * x ============
    xor %ecx, %ecx             # i = 0

.Lp1_outer:
    cmp %r12, %rcx
    jge .Lp1_done

    # rbx = &A[i*n]
    mov %r12, %rax
    imul %rcx, %rax
    lea (%r13, %rax, 8), %rbx

    mov %r10, %r8              # r8 = x
    vxorpd %ymm2, %ymm2, %ymm2  # acc = 0

    mov %r12, %rax
    shr $3, %rax               # rax = n / 8
    test %rax, %rax
    je .Lp1_tail

.Lp1_inner:
    vmovupd (%rbx), %ymm6
    vmulpd (%r8), %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    addq $32, %rbx
    addq $32, %r8
    decq %rax
    jnz .Lp1_inner

.Lp1_tail:
    mov %r12, %rax
    andq $7, %rax              # rax = n % 8
.Lp1_tail_loop:
    test %rax, %rax
    je .Lp1_sum
    movsd (%rbx), %xmm6
    mulsd (%r8), %xmm6
    addsd %xmm6, %xmm2
    addq $8, %rbx
    addq $8, %r8
    decq %rax
    jmp .Lp1_tail_loop

.Lp1_sum:
    # Horizontal sum of 8 doubles in ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2       # [a+e, b+f, c+g, d+h]
    vpermilpd $0x4e, %xmm2, %xmm3    # [c+g, d+h, a+e, b+f]
    vaddpd %xmm3, %xmm2, %xmm2       # [a+c+e+g, b+d+f+h, ...]
    movhlps %xmm2, %xmm3             # xmm3 = b+d+f+h
    vaddsd %xmm3, %xmm2, %xmm2       # xmm2 = total sum

    movsd %xmm2, (%r15, %rcx, 8)    # tmp[i] = dot

    incq %rcx
    jmp .Lp1_outer

.Lp1_done:
    # ============ Phase 2: y = alpha*tmp + beta*(B*x) ============
    movsd (%rsp), %xmm0        # alpha
    movsd 8(%rsp), %xmm1       # beta

    xor %ecx, %ecx             # i = 0

.Lp2_outer:
    cmp %r12, %rcx
    jge .Lp2_done

    # rbx = &B[i*n]
    mov %r12, %rax
    imul %rcx, %rax
    lea (%r14, %rax, 8), %rbx

    mov %r10, %r8              # r8 = x
    vxorpd %ymm2, %ymm2, %ymm2

    mov %r12, %rax
    shr $3, %rax
    test %rax, %rax
    je .Lp2_tail

.Lp2_inner:
    vmovupd (%rbx), %ymm6
    vmulpd (%r8), %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    addq $32, %rbx
    addq $32, %r8
    decq %rax
    jnz .Lp2_inner

.Lp2_tail:
    mov %r12, %rax
    andq $7, %rax
.Lp2_tail_loop:
    test %rax, %rax
    je .Lp2_sum
    movsd (%rbx), %xmm6
    mulsd (%r8), %xmm6
    addsd %xmm6, %xmm2
    addq $8, %rbx
    addq $8, %r8
    decq %rax
    jmp .Lp2_tail_loop

.Lp2_sum:
    # Horizontal sum of 8 doubles in ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $0x4e, %xmm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    movhlps %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    # y[i] = alpha * tmp[i] + beta * dot
    movsd (%r15, %rcx, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3      # alpha * tmp[i]
    vmulsd %xmm1, %xmm2, %xmm2      # beta * dot
    vaddsd %xmm3, %xmm2, %xmm2      # sum

    movsd %xmm2, (%r11, %rcx, 8)   # y[i] = result

    incq %rcx
    jmp .Lp2_outer

.Lp2_done:
    addq $16, %rsp
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
