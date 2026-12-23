.globl gemm
.text

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    # Save alpha and beta on the stack
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # r12 = ni, r13 = nj, r14 = nk
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14

    # rbp = B base, rbx = A_row, r15 = C_row
    mov %r9, %rbp
    mov %r8, %rbx
    mov %rcx, %r15

    # i = 0
    xor %eax, %eax

.Li:
    # j loop over full 8-element blocks
    xor %ecx, %ecx
.Lj:
    mov %r13, %r11
    sub %rcx, %r11
    cmp $8, %r11
    jb .Lrem

    # Vector accumulator for 8 columns
    vpxor %xmm0, %xmm0, %xmm0
    xor %edx, %edx
    lea (%rbp, %rcx, 8), %rsi
    mov %rbx, %rdi

.Lk:
    vbroadcastsd (%rdi), %xmm1
    vmovupd (%rsi), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    add $8, %rdi
    lea (%rsi, %r13, 8), %rsi

    inc %rdx
    cmp %r14, %rdx
    jne .Lk

    # C[i][rcx..rcx+7] = alpha * acc + beta * C[i][rcx..rcx+7]
    lea (%r15, %rcx, 8), %rdi
    vmovupd (%rdi), %xmm1
    vmulpd 0(%rsp), %xmm0, %xmm2
    vmulpd 8(%rsp), %xmm1, %xmm3
    vaddpd %xmm2, %xmm3, %xmm3
    vmovupd %xmm3, (%rdi)

    add $8, %rcx
    jmp .Lj

.Lrem:
    # Scalar remainder: columns rcx through nj-1
    cmp %r13, %rcx
    jae .Lnext_i

.Lrem_col:
    vpxor %xmm0, %xmm0, %xmm0
    mov %rbx, %rdi
    lea (%rbp, %rcx, 8), %rsi
    xor %edx, %edx

.Lrem_k:
    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    add $8, %rdi
    lea (%rsi, %r13, 8), %rsi

    inc %rdx
    cmp %r14, %rdx
    jne .Lrem_k

    lea (%r15, %rcx, 8), %rdi
    movsd (%rdi), %xmm1
    vmulpd 0(%rsp), %xmm0, %xmm2
    vmulpd 8(%rsp), %xmm1, %xmm3
    vaddpd %xmm2, %xmm3, %xmm3
    movsd %xmm3, (%rdi)

    inc %rcx
    cmp %r13, %rcx
    jb .Lrem_col

.Lnext_i:
    lea (%rbx, %r14, 8), %rbx
    lea (%r15, %r13, 8), %r15

    inc %rax
    cmp %r12, %rax
    jb .Li

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
