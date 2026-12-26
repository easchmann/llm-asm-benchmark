    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Callee-saved registers we will use:
    #   r13 = A, r14 = n, r15 = n & -4
    #   rbx = y, r12 = z
    #   xmm8 = alpha, xmm9 = beta
    #
    # On entry:
    #   A = rsi, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
    #   w = [rsp+48], x = [rsp+56], y = [rsp+64], z = [rsp+72]
    # after the 5 pushes, offset adjusts accordingly.

    movq %rsi, %r13              # A
    movq %rdi, %r14              # n
    movq %rdi, %r15
    andq $-4, %r15               # r15 = n & ~3

    # Load stack arguments
    movq 48(%rsp), %r10          # w
    movq 56(%rsp), %r11          # x
    movq 64(%rsp), %rbx          # y
    movq 72(%rsp), %r12          # z

    # Save alpha and beta in xmm8, xmm9
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Save v1 (rcx) and v2 (r9) on the stack because we will need
    # them in loop 1 and must not lose them.
    subq $16, %rsp
    movq %rcx, 0(%rsp)           # v1
    movq %r9, 8(%rsp)            # v2

    # ---- Step 1: A += u1 * v1^T + u2 * v2^T ----
    xorl %eax, %eax              # i = 0
.L1_row:
    cmpq %rax, %r14
    jl  .L1_done

    # broadcast u1[i] and u2[i]
    movsd (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm6    # u1[i]
    movsd (%r8,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm7    # u2[i]

    # row pointer: rsi = A + i*n
    movq %r13, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rcx, %rsi

    # load v1, v2 from saved stack slots
    movq 0(%rsp), %rdx           # v1
    movq 8(%rsp), %rcx           # v2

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
    # We no longer need v1/v2/u1/u2. Use rdx as row index.
    xorl %eax, %eax              # row r = 0
.L2_row:
    cmpq %rax, %r14
    jl  .L2_done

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
    jl  .L4_done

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
    addq $16, %rsp               # remove saved v1/v2 slot
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemver, .-gemver
