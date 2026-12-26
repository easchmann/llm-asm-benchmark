.globl gemver
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # After 5 pushes, rsp is 40 bytes below entry. 
    # Stack parameters at entry were at rsp+8 (w), rsp+16 (x), rsp+24 (y), rsp+32 (z)
    # After pushes, they're at rsp+48, rsp+56, rsp+64, rsp+72

    # Save alpha and beta
    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9

    movq 48(%rsp), %r10   # w
    movq 56(%rsp), %r11   # x
    movq 64(%rsp), %rbx   # y
    movq 72(%rsp), %r12   # z

    movq %rdi, %rcx
    shlq $3, %rcx         # rcx = 8*n

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %r14, %r14
    movq %rsi, %r13
    movq %rdi, %r15
    andq $-4, %r15

.Lrow_loop_1:
    cmpq %rdi, %r14
    jge .Lend_loop_1
    # broadcast u1[i]
    vmovsd (%rdx,%r14,8), %xmm6
    vpermilpd $0, %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6
    # broadcast u2[i]
    vmovsd (%r8,%r14,8), %xmm7
    vpermilpd $0, %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7
    xorl %eax, %eax
.Lcol_loop_1:
    cmpq %r15, %rax
    jge .Ltail_1
    vmovupd (%r13,%rax,8), %ymm2
    vmovupd (%r9,%rax,8), %ymm3         # v1[j]
    vmovupd (%r9,%rax,8), %ymm4         # v2[j]
    vmulpd %ymm6, %ymm3, %ymm5
    vaddpd %ymm2, %ymm5, %ymm2
    vmulpd %ymm7, %ymm4, %ymm5
    vaddpd %ymm2, %ymm5, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lcol_loop_1
.Ltail_1:
    cmpq %rdi, %rax
    jge .Lnext_row_1
    # broadcast scalar (xmm) for tail
    vmovsd (%rdx,%r14,8), %xmm6
    vmovsd (%r8,%r14,8), %xmm7
.Ltail_col_1:
    vmovsd (%r13,%rax,8), %xmm0
    vmovsd (%r9,%rax,8), %xmm1
    vmulsd %xmm6, %xmm1, %xmm5
    vaddsd %xmm0, %xmm5, %xmm0
    vmovsd (%r9,%rax,8), %xmm1
    vmulsd %xmm7, %xmm1, %xmm5
    vaddsd %xmm0, %xmm5, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .Ltail_col_1
.Lnext_row_1:
    addq %rcx, %r13
    incq %r14
    jmp .Lrow_loop_1
.Lend_loop_1:

    # Step 2: x = x + beta * A^T y
    xorq %r14, %r14
    movq %rsi, %r13
.Lrow_loop_2:
    cmpq %rdi, %r14
    jge .Lend_loop_2
    vmovsd (%rbx,%r14,8), %xmm2
    vmulsd %xmm9, %xmm2, %xmm2       # beta*y[r]
    vpermilpd $0, %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    xorl %eax, %eax
.Lcol_loop_2:
    cmpq %r15, %rax
    jge .Ltail_2
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lcol_loop_2
.Ltail_2:
    cmpq %rdi, %rax
    jge .Lnext_row_2
    vmovsd (%rbx,%r14,8), %xmm2
    vmulsd %xmm9, %xmm2, %xmm2
.Ltail_col_2:
    vmovsd (%r13,%rax,8), %xmm3
    vmovsd (%r11,%rax,8), %xmm4
    vmulsd %xmm2, %xmm3, %xmm5
    vaddsd %xmm4, %xmm5, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .Ltail_col_2
.Lnext_row_2:
    addq %rcx, %r13
    incq %r14
    jmp .Lrow_loop_2
.Lend_loop_2:

    # Step 3: x = x + z
    xorl %eax, %eax
.Lloop_3:
    cmpq %r15, %rax
    jge .Ltail_3
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp .Lloop_3
.Ltail_3:
    cmpq %rdi, %rax
    jge .Lend_3
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .Ltail_3
.Lend_3:

    # Step 4: w = w + alpha * A x
    xorq %r14, %r14
    movq %rsi, %r13
.Lrow_loop_4:
    cmpq %rdi, %r14
    jge .Lend_4
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Lcol_loop_4:
    cmpq %r15, %rax
    jge .Lreduce_4
    vmovupd (%r13,%rax,8), %ymm2
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0
    addq $4, %rax
    jmp .Lcol_loop_4
.Lreduce_4:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    cmpq %rdi, %rax
    jge .Lupdate_w_4
.Ltail_4:
    vmovsd (%r13,%rax,8), %xmm2
    vmovsd (%r11,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm0, %xmm2, %xmm0
    incq %rax
    cmpq %rdi, %rax
    jl .Ltail_4
.Lupdate_w_4:
    vmulsd %xmm8, %xmm0, %xmm0      # alpha * d
    vmovsd (%r10,%r14,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%r14,8)
.Lnext_row_4:
    addq %rcx, %r13
    incq %r14
    jmp .Lrow_loop_4
.Lend_4:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
