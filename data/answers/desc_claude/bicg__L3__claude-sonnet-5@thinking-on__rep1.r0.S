    .globl bicg
    .text
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # 7th argument (r) was at [rsp+8] on entry; after 6 pushes it is at [rsp+56]
    mov 56(%rsp), %r11      # r11 = r  (double*)

    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = s
    mov %r8,  %rbx          # rbx = q
    mov %r9,  %rbp          # rbp = p

    lea (,%r12,8), %r9      # r9 = m * 8  (row stride in bytes)

    # ---------- zero s[0..m-1] ----------
    mov %r15, %rax
    mov %r12, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
zero_loop4:
    cmp $4, %rcx
    jl zero_tail
    vmovupd %ymm0, (%rax)
    add $32, %rax
    sub $4, %rcx
    jmp zero_loop4
zero_tail:
    test %rcx, %rcx
    jz zero_done
zero_tail_loop:
    vmovsd %xmm0, (%rax)
    add $8, %rax
    dec %rcx
    jnz zero_tail_loop
zero_done:

    test %r13, %r13
    jz done_all

    mov %r14, %r10          # r10 = current row pointer into A

outer_loop:
    vbroadcastsd (%r11), %ymm1    # ymm1 = r[i] broadcast to 4 lanes
    vxorpd %ymm2, %ymm2, %ymm2    # ymm2 = vector accumulator for q[i]
    vxorpd %xmm8, %xmm8, %xmm8    # xmm8 = scalar accumulator for q[i] tail

    mov %r10, %rax          # a_j = current row of A
    mov %rbp, %rdx          # p_j = p
    mov %r15, %rcx          # s_j = s
    mov %r12, %rdi          # inner counter = m

inner_loop4:
    cmp $4, %rdi
    jl inner_tail
    vmovupd (%rax), %ymm3         # A[i, j..j+3]
    vmovupd (%rdx), %ymm4         # p[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2   # qacc += A*p

    vmovupd (%rcx), %ymm6         # s[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm7   # A * r[i]
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx)         # s[j..j+3] += A*r[i]

    add $32, %rax
    add $32, %rdx
    add $32, %rcx
    sub $4, %rdi
    jmp inner_loop4

inner_tail:
    test %rdi, %rdi
    jz inner_done
inner_tail_loop:
    vmovsd (%rax), %xmm3
    vmovsd (%rdx), %xmm4
    vmulsd %xmm4, %xmm3, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8     # scalar qacc += A*p

    vmovsd (%rcx), %xmm6
    vmulsd %xmm1, %xmm3, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%rcx)           # s[j] += A*r[i]

    add $8, %rax
    add $8, %rdx
    add $8, %rcx
    dec %rdi
    jnz inner_tail_loop
inner_done:

    vextractf128 $1, %ymm2, %xmm9
    vaddpd %xmm9, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm8, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx)           # q[i] = reduced sum

    add $8, %rbx
    add $8, %r11
    add %r9, %r10
    dec %r13
    jnz outer_loop

done_all:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
