    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r12        # m
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %rbx        # s
    mov %r8, %r15         # q
    mov %r9, %r8          # p
    mov 16(%rbp), %r9     # r (after 5 pushes + rbp)

    # Zero out s (m elements) and q (n elements)
    vxorpd %xmm0, %xmm0, %xmm0
    mov %r12, %rax
    mov %rbx, %rdi
.L_zero_s:
    test %rax, %rax
    je .L_zero_q
    movsd %xmm0, (%rdi)
    add $8, %rdi
    dec %rax
    jmp .L_zero_s

.L_zero_q:
    mov %r13, %rax
    mov %r15, %rdi
.L_zero_q_loop:
    test %rax, %rax
    je .L_compute_q
    movsd %xmm0, (%rdi)
    add $8, %rdi
    dec %rax
    jmp .L_zero_q_loop

.L_compute_q:
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    xor %r10, %r10        # i = 0
.L_q_outer:
    cmp %r13, %r10
    jge .L_compute_s

    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11        # j = 0

.L_q_inner:
    cmp %r12, %r11
    jge .L_q_store

    # q[i] += A[i*m+j] * p[j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    add %r14, %rax        # &A[i*m+j]

    lea (%r11,%r11,1), %rcx  # 2*j
    shl $2, %rcx              # 8*j
    add %r8, %rcx             # &p[j]

    movsd (%rcx), %xmm1
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %r11
    jmp .L_q_inner

.L_q_store:
    mov %r10, %rax
    shl $3, %rax
    add %r15, %rax
    movsd %xmm0, (%rax)

    inc %r10
    jmp .L_q_outer

.L_compute_s:
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    xor %r10, %r10        # j = 0
.L_s_outer:
    cmp %r12, %r10
    jge .L_done

    vxorpd %xmm0, %xmm0, %xmm0
    xor %r11, %r11        # i = 0

.L_s_inner:
    cmp %r13, %r11
    jge .L_s_store

    # s[j] += A[i*m+j] * r[i]
    mov %r11, %rax
    imul %r12, %rax
    add %r10, %rax
    shl $3, %rax
    add %r14, %rax        # &A[i*m+j]

    mov %r11, %rcx
    shl $3, %rcx
    add %r9, %rcx         # &r[i]

    movsd (%rcx), %xmm1
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %r11
    jmp .L_s_inner

.L_s_store:
    mov %r10, %rax
    shl $3, %rax
    add %rbx, %rax
    movsd %xmm0, (%rax)

    inc %r10
    jmp .L_s_outer

.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size bicg, .-bicg
