    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack args: w, x, y, z at offsets 48,56,64,72
    movq 48(%rsp), %r10    # w
    movq 56(%rsp), %r11    # x
    movq 64(%rsp), %rbx    # y
    movq 72(%rsp), %r12    # z

    # Save alpha and beta in stack memory
    subq $32, %rsp
    vmovapd %xmm0, (%rsp)     # save alpha
    vmovapd %xmm1, 16(%rsp)   # save beta

    # r15 = n & -4
    movq %rdi, %r15
    andq $-4, %r15

    xorl %r14d, %r14d     # row = 0

.L_loop_A_rows:
    cmpq %rdi, %r14
    jae .L_A_done

    # broadcast u1[row]
    vmovsd (%rdx,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    # broadcast u2[row]
    vmovsd (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # r13 = A + row*n
    movq %rsi, %r13
    imulq %rdi, %r14
    addq %r14, %r13

    xorl %eax, %eax       # col = 0

.L_loop_A_cols_vec:
    cmpq %r15, %rax
    jae .L_loop_A_cols_tail

    vmovupd (%rcx,%rax,8), %ymm4        # v1[col..col+3]
    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd (%r13,%rax,8), %ymm5, %ymm5

    vmovupd (%r9,%rax,8), %ymm6         # v2[col..col+3]
    vmulpd %ymm3, %ymm6, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7

    vmovupd %ymm7, (%r13,%rax,8)

    addq $4, %rax
    jmp .L_loop_A_cols_vec

.L_loop_A_cols_tail:
    cmpq %rdi, %rax
    jae .L_next_A_row

    vmovsd (%rcx,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm5
    vaddsd (%r13,%rax,8), %xmm5, %xmm5

    vmovsd (%r9,%rax,8), %xmm6
    vmulsd %xmm3, %xmm6, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7

    vmovsd %xmm7, (%r13,%rax,8)
    incq %rax
    jmp .L_loop_A_cols_tail

.L_next_A_row:
    incq %r14
    jmp .L_loop_A_rows

.L_A_done:

    # Step 2: x += beta * A^T y
    vmovapd 16(%rsp), %xmm9     # beta
    xorl %r13d, %r13d      # row r = 0
.L_loop_At_rows:
    cmpq %rdi, %r13
    jae .L_At_done

    # t = beta * y[r]
    vmovsd (%rbx,%r13,8), %xmm10
    vmulsd %xmm9, %xmm10, %xmm10
    vbroadcastsd %xmm10, %ymm10

    # r14 = A + row*n
    movq %rsi, %r14
    imulq %rdi, %r13
    addq %r13, %r14

    xorl %eax, %eax

.L_loop_At_vec:
    cmpq %r15, %rax
    jae .L_loop_At_tail

    vmovupd (%r14,%rax,8), %ymm11
    vmulpd %ymm10, %ymm11, %ymm12
    vaddpd (%r11,%rax,8), %ymm12, %ymm12
    vmovupd %ymm12, (%r11,%rax,8)

    addq $4, %rax
    jmp .L_loop_At_vec

.L_loop_At_tail:
    cmpq %rdi, %rax
    jae .L_next_At_row

    vmovsd (%r14,%rax,8), %xmm11
    vmulsd %xmm10, %xmm11, %xmm12
    vaddsd (%r11,%rax,8), %xmm12, %xmm12
    vmovsd %xmm12, (%r11,%rax,8)
    incq %rax
    jmp .L_loop_At_tail

.L_next_At_row:
    incq %r13
    jmp .L_loop_At_rows

.L_At_done:

    # Step 3: x += z
    xorl %eax, %eax
.L_loop_z_vec:
    cmpq %r15, %rax
    jae .L_loop_z_tail
    vmovupd (%r12,%rax,8), %ymm10
    vaddpd (%r11,%rax,8), %ymm10, %ymm10
    vmovupd %ymm10, (%r11,%rax,8)
    addq $4, %rax
    jmp .L_loop_z_vec

.L_loop_z_tail:
    cmpq %rdi, %rax
    jae .L_z_done
    vmovsd (%r12,%rax,8), %xmm10
    vaddsd (%r11,%rax,8), %xmm10, %xmm10
    vmovsd %xmm10, (%r11,%rax,8)
    incq %rax
    jmp .L_loop_z_tail

.L_z_done:

    # Step 4: w += alpha * A x
    vmovapd (%rsp), %xmm8     # alpha
    xorl %r14d, %r14d     # row = 0

.L_loop_Ax_rows:
    cmpq %rdi, %r14
    jae .L_Ax_done

    # r13 = A + row*n
    movq %rsi, %r13
    imulq %rdi, %r14
    addq %r14, %r13

    vxorpd %ymm12, %ymm12, %ymm12   # accumulator

    xorl %eax, %eax

.L_loop_Ax_vec:
    cmpq %r15, %rax
    jae .L_loop_Ax_tail
    vmovupd (%r13,%rax,8), %ymm13
    vmovupd (%r11,%rax,8), %ymm14
    vmulpd %ymm13, %ymm14, %ymm15
    vaddpd %ymm15, %ymm12, %ymm12
    addq $4, %rax
    jmp .L_loop_Ax_vec

.L_loop_Ax_tail:
    cmpq %rdi, %rax
    jae .L_Ax_reduce
    vmovsd (%r13,%rax,8), %xmm13
    vmulsd (%r11,%rax,8), %xmm13, %xmm15
    vaddsd %xmm15, %xmm12, %xmm12
    incq %rax
    jmp .L_loop_Ax_tail

.L_Ax_reduce:
    # Reduce ymm12
    vextractf128 $1, %ymm12, %xmm13
    vaddpd %xmm13, %xmm12, %xmm12
    vpermilpd $1, %xmm12, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12

    # w[row] += alpha * dot
    vmovsd (%r10,%r14,8), %xmm14
    vmulsd %xmm8, %xmm12, %xmm12
    vaddsd %xmm12, %xmm14, %xmm14
    vmovsd %xmm14, (%r10,%r14,8)

    incq %r14
    jmp .L_loop_Ax_rows

.L_Ax_done:
    addq $32, %rsp
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
