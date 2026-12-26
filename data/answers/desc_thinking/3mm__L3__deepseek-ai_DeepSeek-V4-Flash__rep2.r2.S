    .text
    .globl mm3
    .type mm3, @function

mm3:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # r9=E, 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F
    # 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    sub $80, %rsp

    # Save arguments to local stack area (offset from rbp)
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8, -40(%rbp)      # nm
    mov %r9, -48(%rbp)      # E
    # Now stack arguments are at:
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F,
    # 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     # save A
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)     # save B
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)     # save F
    mov 40(%rbp), %rax
    mov %rax, 0(%rsp)       # save C
    mov 48(%rbp), %rax
    mov %rax, 8(%rsp)       # save D
    mov 56(%rbp), %rax
    mov %rax, 16(%rsp)      # save G

    # Step 1: E = A * B, ni x nj
    mov -8(%rbp), %r14      # ni
    mov -16(%rbp), %r13     # nj
    mov -24(%rbp), %r12     # nk
    mov -48(%rbp), %rbx     # E

    xor %r15, %r15          # i
.L_loop_i:
    cmp %r14, %r15
    jge .L_done_E
    xor %r10, %r10          # j
.L_loop_j:
    cmp %r13, %r10
    jge .L_next_i
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11          # k
.L_loop_k:
    cmp %r12, %r11
    jge .L_store_E
    mov -56(%rbp), %rax     # A
    mov %r15, %rcx
    imul %r12, %rcx
    add %r11, %rcx
    vmovsd (%rax,%rcx,8), %xmm1
    mov -64(%rbp), %rax     # B
    mov %r11, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .L_loop_k
.L_store_E:
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    lea (%rbx,%rax,8), %rcx
    vmovsd %xmm0, (%rcx)
    inc %r10
    jmp .L_loop_j
.L_next_i:
    inc %r15
    jmp .L_loop_i
.L_done_E:

    # Step 2: F = C * D, nj x nl
    mov -16(%rbp), %r14     # nj
    mov -32(%rbp), %r13     # nl
    mov -40(%rbp), %r12     # nm
    mov -72(%rbp), %rbx     # F

    xor %r15, %r15          # j
.L_loop_j2:
    cmp %r14, %r15
    jge .L_done_F
    xor %r10, %r10          # l
.L_loop_l:
    cmp %r13, %r10
    jge .L_next_j2
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11          # m
.L_loop_m:
    cmp %r12, %r11
    jge .L_store_F
    mov 0(%rsp), %rax       # C
    mov %r15, %rcx
    imul %r12, %rcx
    add %r11, %rcx
    vmovsd (%rax,%rcx,8), %xmm1
    mov 8(%rsp), %rax       # D
    mov %r11, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .L_loop_m
.L_store_F:
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    lea (%rbx,%rax,8), %rcx
    vmovsd %xmm0, (%rcx)
    inc %r10
    jmp .L_loop_l
.L_next_j2:
    inc %r15
    jmp .L_loop_j2
.L_done_F:

    # Step 3: G = E * F, ni x nl
    mov -8(%rbp), %r14      # ni
    mov -32(%rbp), %r13     # nl
    mov -16(%rbp), %r12     # nj
    mov -48(%rbp), %rax     # E
    mov -72(%rbp), %rbx     # F
    mov 16(%rsp), %rdx      # G

    xor %r15, %r15          # i
.L_loop_i3:
    cmp %r14, %r15
    jge .L_done_G
    xor %r10, %r10          # l
.L_loop_l3:
    cmp %r13, %r10
    jge .L_next_i3
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11          # j
.L_loop_j3:
    cmp %r12, %r11
    jge .L_store_G
    mov %r15, %rcx
    imul %r12, %rcx
    add %r11, %rcx
    lea (%rax,%rcx,8), %rsi
    vmovsd (%rsi), %xmm1
    mov %r11, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    lea (%rbx,%rcx,8), %rsi
    vmovsd (%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .L_loop_j3
.L_store_G:
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    lea (%rdx,%rax,8), %rcx
    vmovsd %xmm0, (%rcx)
    inc %r10
    jmp .L_loop_l3
.L_next_i3:
    inc %r15
    jmp .L_loop_i3
.L_done_G:

    add $80, %rsp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    .size mm3, .-mm3
