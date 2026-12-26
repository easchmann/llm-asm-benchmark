.text
.globl gemm
.type gemm, @function

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10
    sub $80, %rsp

    movdqu %xmm6, 0(%rsp)
    movdqu %xmm7, 16(%rsp)
    movdqu %xmm8, 32(%rsp)
    movdqu %xmm9, 48(%rsp)
    movdqu %xmm10, 64(%rsp)

    # Save arguments to callee-saved registers
    mov %rdi, %r12       # r12 = ni
    mov %rsi, %r13       # r13 = nj
    mov %rcx, %rbx       # rbx = C pointer
    mov %r8, %r14        # r14 = A pointer
    mov %r9, %r15        # r15 = B pointer
    movapd %xmm0, %xmm7  # xmm7 = alpha
    movapd %xmm1, %xmm6  # xmm6 = beta
    # rdi = nk (unchanged)

    xor %r11, %r11       # i = 0

.Louter:
    # C_row = C + i * nj * 8
    mov %r11, %rax
    imul %r13, %rax
    lea (%rbx, %rax, 8), %r10

    # A_row = A + i * nk * 8
    mov %r11, %rax
    imul %rdi, %rax
    lea (%r14, %rax, 8), %r8

    xor %rcx, %rcx       # j = 0

.Lj_loop:
    cmp %r13, %rcx
    je .Lnext_i

    # remaining = nj - j
    mov %r13, %rax
    sub %rcx, %rax

    cmp $4, %rax
    jb .Lscalar

    # === Vector path: process 4 doubles ===
    movupd (%r10, %rcx, 8), %xmm8
    mulpd %xmm6, %xmm8

    xor %rdx, %rdx       # k = 0

.Lk_loop:
    movsd (%r8, %rdx, 8), %xmm9
    mulsd %xmm7, %xmm9
    unpcklpd %xmm9, %xmm9

    mov %rdx, %rax
    imul %r13, %rax
    lea (%r15, %rax, 8), %r9
    movupd (%r9, %rcx, 8), %xmm10

    mulpd %xmm9, %xmm10
    addpd %xmm10, %xmm8

    incq %rdx
    cmp %rdi, %rdx
    jb .Lk_loop

    movupd %xmm8, (%r10, %rcx, 8)
    addq $4, %rcx
    jmp .Lj_loop

.Lscalar:
    mov %rax, %rsi       # rsi = remaining (1, 2, or 3)
    xor %rdx, %rdx       # rdx = m

.Lscalar_elem:
    lea (%rcx, %rdx), %rax
    lea (%r10, %rax, 8), %rax
    movsd (%rax), %xmm8
    mulsd %xmm6, %xmm8

    xor %r9, %r9         # k = 0

.Lscalar_k:
    movsd (%r8, %r9, 8), %xmm9
    mulsd %xmm7, %xmm9

    mov %r9, %rax
    imul %r13, %rax
    add %rcx, %rax
    add %rdx, %rax
    lea (%r15, %rax, 8), %rax
    movsd (%rax), %xmm10

    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm8

    incq %r9
    cmp %rdi, %r9
    jb .Lscalar_k

    lea (%rcx, %rdx), %rax
    lea (%r10, %rax, 8), %rax
    movsd %xmm8, (%rax)

    incq %rdx
    cmp %rsi, %rdx
    jb .Lscalar_elem

    add %rsi, %rcx
    jmp .Lj_loop

.Lnext_i:
    incq %r11
    cmp %r12, %r11
    jb .Louter

    # Epilogue
    movdqu 0(%rsp), %xmm6
    movdqu 16(%rsp), %xmm7
    movdqu 32(%rsp), %xmm8
    movdqu 48(%rsp), %xmm9
    movdqu 64(%rsp), %xmm10

    addq $80, %rsp
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
