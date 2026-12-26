.text
.globl atax
.type atax, @function

atax:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12   # r12 = m
    mov %rsi, %r13   # r13 = n
    mov %rdx, %r14   # r14 = A
    mov %rcx, %r15   # r15 = x
    mov %r8, %rdi    # rdi = y
    mov %r9, %rsi    # rsi = tmp

    # ===== Step 1: tmp = A * x =====
    xor %rax, %rax

.Ls1_outer:
    cmp %r12, %rax
    jge .Ls1_done

    # rdx = &A[i*n]
    mov %r13, %rcx
    imul %rax, %rcx
    lea (%r14, %rcx, 8), %rdx

    mov %r15, %r11
    vxorpd %ymm0, %ymm0, %ymm0

    # Vector part: n/4 groups of 4
    mov %r13, %rcx
    shr $2, %rcx

.Ls1_vec:
    test %rcx, %rcx
    jle .Ls1_rem
    vmovupd (%rdx), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rdx
    add $32, %r11
    dec %rcx
    jmp .Ls1_vec

.Ls1_rem:
    mov %r13, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jle .Ls1_reduce

.Ls1_rem_loop:
    vmovsd (%rdx), %xmm1
    vmovsd (%r11), %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    add $8, %rdx
    add $8, %r11
    dec %rcx
    jne .Ls1_rem_loop

.Ls1_reduce:
    # Reduce ymm0 (4 doubles) to a scalar
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0          # xmm0 = [a+c, b+d]
    movhlps %xmm0, %xmm1        # xmm1 low = b+d
    addsd %xmm1, %xmm0          # xmm0 low = a+b+c+d
    mov %rax, %rcx
    movsd %xmm0, (%rsi, %rcx, 8)

    inc %rax
    jmp .Ls1_outer

.Ls1_done:
    # ===== Step 2: y = A^T * tmp =====
    # Zero y (n doubles)
    mov %rdi, %rbx
    vxorpd %ymm0, %ymm0, %ymm0

    mov %r13, %rcx
    shr $2, %rcx

.Lzero_vec:
    test %rcx, %rcx
    jle .Lzero_rem
    vmovupd %ymm0, (%rbx)
    add $32, %rbx
    dec %rcx
    jmp .Lzero_vec

.Lzero_rem:
    mov %r13, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jle .Ls2_outer

.Lzero_rem_loop:
    vmovsd %xmm0, (%rbx)
    add $8, %rbx
    dec %rcx
    jne .Lzero_rem_loop

    # for i in 0..m-1: y += tmp[i] * A[i,:]
    xor %rax, %rax

.Ls2_outer:
    cmp %r12, %rax
    jge .Ls2_done

    # ymm2 = broadcast(tmp[i])
    mov %rax, %rcx
    movlpd (%rsi, %rcx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm2

    # rdx = &A[i*n]
    mov %r13, %rcx
    imul %rax, %rcx
    lea (%r14, %rcx, 8), %rdx

    # Inner loop: n/4 groups
    mov %r13, %rcx
    shr $2, %rcx
    mov %rdi, %rbx

.Ls2_inner_vec:
    test %rcx, %rcx
    jle .Ls2_inner_rem
    vmovupd (%rdx), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vmovupd (%rbx), %ymm3
    vaddpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)
    add $32, %rdx
    add $32, %rbx
    dec %rcx
    jmp .Ls2_inner_vec

.Ls2_inner_rem:
    mov %r13, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jle .Ls2_next_i

.Ls2_inner_rem_loop:
    movsd (%rdx), %xmm3
    vmulpd %xmm2, %xmm3, %xmm3
    addsd (%rbx), %xmm3
    movsd %xmm3, (%rbx)
    add $8, %rdx
    add $8, %rbx
    dec %rcx
    jne .Ls2_inner_rem_loop

.Ls2_next_i:
    inc %rax
    jmp .Ls2_outer

.Ls2_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size atax, .-atax
