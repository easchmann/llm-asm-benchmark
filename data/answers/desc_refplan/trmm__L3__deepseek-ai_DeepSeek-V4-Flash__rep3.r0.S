    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

    movq %rsi, %r14          # r14 = n
    movq %rsi, %r12
    andq $-4, %r12            # r12 = vector column count (n aligned down to multiple of 4)

    vbroadcastsd %xmm0, %ymm0 # ymm0 = alpha broadcast

    xorl %r9d, %r9d           # i = 0

.L_row_loop:
    cmpq %rdi, %r9
    jge .L_done

    # r8 = &B[i][0]
    movq %rcx, %r8
    movq %r14, %rax
    imulq %r9, %rax
    shlq $3, %rax
    addq %rax, %r8

    # k = i+1
    movq %r9, %r11
    incq %r11

.L_k_loop:
    cmpq %rdi, %r11
    jge .L_scale_row

    # rax = &A[k][i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    shlq $3, %rax
    addq %rdx, %rax

    vbroadcastsd (%rax), %ymm2   # A[k][i] broadcast

    # r10 = &B[k][0]
    movq %rcx, %r10
    movq %r14, %rax
    imulq %r11, %rax
    shlq $3, %rax
    addq %rax, %r10

    # Vector part
    xorl %ebx, %ebx
.L_vec:
    cmpq %r12, %rbx
    jge .L_scalar

    vmovupd (%r10,%rbx,8), %ymm3
    vmovupd (%r8,%rbx,8), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)

    addq $4, %rbx
    jmp .L_vec

.L_scalar:
    cmpq %r14, %rbx
    jge .L_next_k

    movsd (%r10,%rbx,8), %xmm3
    movsd (%r8,%rbx,8), %xmm4
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%rbx,8)

    incq %rbx
    jmp .L_scalar

.L_next_k:
    incq %r11
    jmp .L_k_loop

.L_scale_row:
    # Scale row i by alpha
    xorl %ebx, %ebx
.L_scale_vec:
    cmpq %r12, %rbx
    jge .L_scale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq $4, %rbx
    jmp .L_scale_vec

.L_scale_scalar:
    cmpq %r14, %rbx
    jge .L_next_row

    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)

    incq %rbx
    jmp .L_scale_scalar

.L_next_row:
    incq %r9
    jmp .L_row_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
