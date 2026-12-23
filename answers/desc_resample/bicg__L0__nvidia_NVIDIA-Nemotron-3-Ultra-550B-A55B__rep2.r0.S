.section .text
.globl bicg
.type bicg, @function
bicg:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # m
    mov %rsi, %r13          # n
    mov %rdx, %r14          # A
    mov %rcx, %r15          # s
    mov %r8, %rbp           # q
    mov %r9, %rbx           # p
    mov 56(%rsp), %rdi      # r

    mov %r12, %r10
    shl $3, %r10            # row_stride = m * 8
    mov %r12, %r11
    shr $2, %r11            # vec_count = m / 4
    mov %r12, %r8
    and $3, %r8             # rem = m % 4

    vxorpd %ymm0, %ymm0, %ymm0
    mov %r15, %rax          # s pointer
    mov %r12, %rcx          # m
    cmp $4, %rcx
    jb .zero_rem
.zero_vec_loop:
    vmovupd %ymm0, (%rax)
    add $32, %rax
    sub $4, %rcx
    cmp $4, %rcx
    jae .zero_vec_loop
.zero_rem:
    test %rcx, %rcx
    jz .zero_done
    cmp $2, %rcx
    jb .zero_one
    vmovupd %xmm0, (%rax)
    add $16, %rax
    sub $2, %rcx
    je .zero_done
.zero_one:
    vmovsd %xmm0, (%rax)
.zero_done:

    mov %r14, %rax          # A_row_ptr
    mov %rdi, %rcx          # r_ptr
    # q_ptr in %rbp, s base in %r15, p base in %rbx
    # row_stride in %r10, vec_count in %r11, rem in %r8, n in %r13
.outer_loop:
    vmovsd (%rcx), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vxorpd %xmm7, %xmm7, %xmm7
    vxorpd %ymm6, %ymm6, %ymm6
    mov %rax, %rsi          # A_cur
    mov %r15, %rdi          # s_cur
    mov %rbx, %rdx          # p_cur
    mov %r11, %r9           # vec_count
    test %r9, %r9
    jz .inner_rem_loop
.inner_vec_loop:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmovupd (%rdi), %ymm4
    vmulpd %ymm1, %ymm2, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm5, %ymm6, %ymm6
    add $32, %rsi
    add $32, %rdi
    add $32, %rdx
    dec %r9
    jnz .inner_vec_loop
.inner_rem_loop:
    vextractf128 $1, %ymm6, %xmm5
    vaddpd %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7
    mov %r8, %r9            # rem counter
    test %r9, %r9
    jz .store_q
.rem_loop:
    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmovsd (%rdi), %xmm4
    vmulsd %xmm1, %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi)
    vmulsd %xmm2, %xmm3, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7
    add $8, %rsi
    add $8, %rdi
    add $8, %rdx
    dec %r9
    jnz .rem_loop
.store_q:
    vmovsd %xmm7, (%rbp)
    add $8, %rcx            # r_ptr
    add $8, %rbp            # q_ptr
    add %r10, %rax          # A_row_ptr
    dec %r13                # n
    jnz .outer_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size bicg, .-bicg
