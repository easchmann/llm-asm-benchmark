.globl trmm
.text
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8          # m
    mov %rsi, %r9          # n
    mov %rdx, %r10         # A
    mov %rcx, %r11         # B

    mov %r8, %r12
    shl $3, %r12           # r12 = m*8 (A row stride in bytes)
    mov %r9, %r13
    shl $3, %r13           # r13 = n*8 (B row stride in bytes)

    vbroadcastsd %xmm0, %ymm15   # ymm15 = alpha broadcast (xmm0 keeps alpha intact)

    xor %r14, %r14         # i = 0
    mov %r10, %r15         # base_i -> &A[i][i], starts at A
    mov %r11, %rbx         # rowi_ptr -> &B[i][0], starts at B

.Louter_loop:
    cmp %r8, %r14
    jge .Louter_done

    mov %r8, %rbp
    sub %r14, %rbp
    dec %rbp               # rbp = m - i - 1  (number of inner iterations)

    lea (%r15,%r12), %rsi   # Ak_ptr = base_i + rowAstride  -> &A[i+1][i]
    lea (%rbx,%r13), %rdi   # rowk_ptr = rowi_ptr + rowBstride -> &B[i+1][0]

.Linner_loop:
    test %rbp, %rbp
    jz .Linner_done

    vmovsd (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm1    # ymm1 = A[k][i] broadcast

    xor %rax, %rax
    mov %r9, %rcx

.Lvec_loop:
    cmp %rcx, %rax
    jge .Lvec_tail_setup
    mov %rcx, %rdx
    sub %rax, %rdx
    cmp $4, %rdx
    jl .Lvec_tail_setup

    vmovupd (%rdi,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%rax,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)
    add $4, %rax
    jmp .Lvec_loop

.Lvec_tail_setup:
    cmp %rcx, %rax
    jge .Linner_next

.Lvec_tail_loop:
    cmp %rcx, %rax
    jge .Linner_next
    vmovsd (%rdi,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rbx,%rax,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%rax,8)
    inc %rax
    jmp .Lvec_tail_loop

.Linner_next:
    add %r12, %rsi
    add %r13, %rdi
    dec %rbp
    jmp .Linner_loop

.Linner_done:
    xor %rax, %rax
    mov %r9, %rcx

.Lscale_vec_loop:
    cmp %rcx, %rax
    jge .Lscale_tail_setup
    mov %rcx, %rdx
    sub %rax, %rdx
    cmp $4, %rdx
    jl .Lscale_tail_setup

    vmovupd (%rbx,%rax,8), %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rax,8)
    add $4, %rax
    jmp .Lscale_vec_loop

.Lscale_tail_setup:
    cmp %rcx, %rax
    jge .Louter_next

.Lscale_tail_loop:
    cmp %rcx, %rax
    jge .Louter_next
    vmovsd (%rbx,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%rax,8)
    inc %rax
    jmp .Lscale_tail_loop

.Louter_next:
    add %r12, %r15
    add $8, %r15
    add %r13, %rbx
    inc %r14
    jmp .Louter_loop

.Louter_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
