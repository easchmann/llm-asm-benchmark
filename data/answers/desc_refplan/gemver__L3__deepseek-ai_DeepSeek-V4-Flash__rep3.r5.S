    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # After 5 pushes, the stack layout (from rsp):
    #   rsp+0: saved r15
    #   rsp+8: saved r14
    #   rsp+16: saved r13
    #   rsp+24: saved r12
    #   rsp+32: saved rbx
    #   rsp+40: return address
    #   rsp+48: w
    #   rsp+56: x
    #   rsp+64: y
    #   rsp+72: z

    movq %rdi, %r14              # n
    movq %rsi, %r13              # A
    movq %rdi, %r15
    andq $-4, %r15               # r15 = n & ~3 (vector count)

    # Load stack arguments correctly
    movq 48(%rsp), %r10          # w
    movq 56(%rsp), %r11          # x
    movq 64(%rsp), %rbx          # y
    movq 72(%rsp), %r12          # z

    # Save alpha and beta in xmm8, xmm9
    vmovapd %xmm0, %xmm8         # alpha
    vmovapd %xmm1, %xmm9         # beta

    # Save u1, u2, v1, v2 on the stack because many registers are needed
    subq $32, %rsp
    movq %rdx, 0(%rsp)           # u1
    movq %r8, 8(%rsp)            # u2
    movq %rcx, 16(%rsp)          # v1
    movq %r9, 24(%rsp)           # v2

    # ---- Step 1: A += u1 * v1^T + u2 * v2^T ----
    xorl %eax, %eax              # i = 0
.L1_row:
    cmpq %rax, %r14
    jge .L1_continue
    jmp .L1_done
.L1_continue:
    # broadcast u1[i] and u2[i]
    movq 0(%rsp), %rdx           # u1
    movsd (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm6    # u1[i]
    movq 8(%rsp), %rdx           # u2
    movsd (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm7    # u2[i]

    # row pointer: rsi = A + i*n
    movq %r13, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rcx, %rsi

    movq 16(%rsp), %rdx          # v1
    movq 24(%rsp), %rcx          # v2

    xorl %edi, %edi              # j = 0
.L1_col_vec:
    cmpq %r15, %rdi
    jge .L1_col_scalar
    vmovupd (%rdx,%rdi,8), %ymm2   # v1[j..j+3]
    vmovupd (%rcx,%rdi,8), %ymm3   # v2[j..j+3]
    vmovupd (%rsi,%rdi,8), %ymm4   # A[i,j..j+3]
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdi,8)
    addq $4, %rdi
    jmp .L1_col_vec

.L1_col_scalar:
    cmpq %r14, %rdi
    jge .L1_next
    movsd (%rdx,%rdi,8), %xmm0
    mulsd %xmm6, %xmm0
    movsd (%rsi,%rdi,8), %xmm1
    addsd %xmm0, %xmm1
    movsd (%rcx,%rdi,8), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rdi,8)
    incq %rdi
    jmp .L1_col_scalar

.L1_next:
    incq %rax
    jmp .L1_row

.L1_done:

    # ---- Step 2: x += beta * A^T * y ----
    xorl %eax, %eax              # row r = 0
.L2_row:
    cmpq %rax, %r14
    jge .L2_continue
    jmp .L2_done
.L2_continue:
    # t = beta * y[r]
    movsd (%rbx,%rax,8), %xmm0
    mulsd %xmm9, %xmm0
    vbroadcastsd %xmm0, %ymm5

    # row pointer: rsi = A + r*n
    movq %r13, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rcx, %rsi

    xorl %edi, %edi              # c = 0
.L2_col_vec:
    cmpq %r15, %rdi
    jge .L2_col_scalar
    vmovupd (%rsi,%rdi,8), %ymm0   # A[r,c..c+3]
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd (%r11,%rdi,8), %ymm1   # x[c..c+3]
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rdi,8)
    addq $4, %rdi
    jmp .L2_col_vec

.L2_col_scalar:
    cmpq %r14, %rdi
    jge .L2_next
    movsd (%rsi,%rdi,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd (%r11,%rdi,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rdi,8)
    incq %rdi
    jmp .L2_col_scalar

.L2_next:
    incq %rax
    jmp .L2_row

.L2_done:

    # ---- Step 3: x += z ----
    xorl %eax, %eax
.L3_vec:
    cmpq %r15, %rax
    jge .L3_scalar
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec

.L3_scalar:
    cmpq %r14, %rax
    jge .L3_done
    movsd (%r12,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rax,8)
    incq %rax
    jmp .L3_scalar

.L3_done:

    # ---- Step 4: w += alpha * A * x ----
    xorl %eax, %eax              # i = 0
.L4_row:
    cmpq %rax, %r14
    jge .L4_continue
    jmp .L4_done
.L4_continue:
    # row pointer: rsi = A + i*n
    movq %r13, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rcx, %rsi

    vxorpd %ymm2, %ymm2, %ymm2   # accumulator for the dot product
    xorl %edi, %edi

.L4_col_vec:
    cmpq %r15, %rdi
    jge .L4_col_scalar
    vmovupd (%rsi,%rdi,8), %ymm0
    vmovupd (%r11,%rdi,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %rdi
    jmp .L4_col_vec

.L4_col_scalar:
    cmpq %r14, %rdi
    jge .L4_reduce
    movsd (%rsi,%rdi,8), %xmm0
    movsd (%r11,%rdi,8), %xmm1
    mulsd %xmm0, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2   # add scalar to low lane of accumulator
    incq %rdi
    jmp .L4_col_scalar

.L4_reduce:
    # horizontal sum of ymm2 (all 4 lanes)
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vunpckhpd %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2   # result in xmm2[0]

    vmovsd %xmm2, %xmm0, %xmm0
    mulsd %xmm8, %xmm0           # alpha * dot
    movsd (%r10,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rax,8)

    incq %rax
    jmp .L4_row

.L4_done:
    vzeroupper
    addq $32, %rsp               # remove saved u1/u2/v1/v2 slot
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemver, .-gemver
