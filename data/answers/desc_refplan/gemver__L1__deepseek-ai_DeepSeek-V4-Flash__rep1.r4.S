    .text
    .globl gemver
    .type gemver, @function

# Register usage:
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   After pushing callee-saved: rbx, r12, r13, r14, r15
#   Stack offsets: 0(%rsp)=r15, 8(%rsp)=r14, 16(%rsp)=r13, 24(%rsp)=r12, 32(%rsp)=rbx, 40(%rsp)=retaddr
#   So: 48(%rsp)=w, 56(%rsp)=x, 64(%rsp)=y, 72(%rsp)=z

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 48(%rsp), %r10       # w
    movq 56(%rsp), %r11       # x
    movq 64(%rsp), %rbx       # y
    movq 72(%rsp), %r12       # z

    movq %rdi, %r13           # n
    # Keep A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9
    # alpha in xmm0, beta in xmm1

    # r14 = n & ~3
    movq %r13, %r14
    andq $-4, %r14

    # ========== Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ==========
    xorl %eax, %eax           # i = 0
.L1_row:
    cmpq %r13, %rax
    jge .L1_done

    vbroadcastsd (%rdx,%rax,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%rax,8), %ymm3    # u2[i]

    # r15 = &A[i][0]
    movq %rax, %r15
    imulq %r13, %r15
    leaq (%rsi,%r15,8), %r15

    xorl %edi, %edi           # j = 0
.L1_col_vec:
    cmpq %r14, %rdi
    jge .L1_col_tail
    vmovupd (%rcx,%rdi,8), %ymm4    # v1[j..j+3]
    vmovupd (%r9,%rdi,8), %ymm5     # v2[j..j+3]
    vmovupd (%r15,%rdi,8), %ymm6    # A[i][j..j+3]
    vmulpd %ymm4, %ymm2, %ymm4
    vmulpd %ymm5, %ymm3, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rdi,8)
    addq $4, %rdi
    jmp .L1_col_vec

.L1_col_tail:
    cmpq %r13, %rdi
    jge .L1_next_row
.L1_col_tail_loop:
    movsd (%rcx,%rdi,8), %xmm4
    movsd (%r9,%rdi,8), %xmm5
    movsd (%r15,%rdi,8), %xmm6
    vfmadd231sd %xmm4, %xmm2, %xmm6
    vfmadd231sd %xmm5, %xmm3, %xmm6
    movsd %xmm6, (%r15,%rdi,8)
    incq %rdi
    cmpq %r13, %rdi
    jl .L1_col_tail_loop

.L1_next_row:
    incq %rax
    jmp .L1_row
.L1_done:

    # ========== Loop 2: x[c] += beta * sum_j A[j][c]*y[j] ==========
    vbroadcastsd %xmm1, %ymm7       # beta broadcast
    xorl %eax, %eax                 # j = 0
.L2_row:
    cmpq %r13, %rax
    jge .L2_done

    vbroadcastsd (%rbx,%rax,8), %ymm2   # y[j]
    vmulpd %ymm7, %ymm2, %ymm2          # beta*y[j]

    # r15 = &A[j][0]
    movq %rax, %r15
    imulq %r13, %r15
    leaq (%rsi,%r15,8), %r15

    xorl %edi, %edi                 # c = 0
.L2_col_vec:
    cmpq %r14, %rdi
    jge .L2_col_tail
    vmovupd (%r15,%rdi,8), %ymm3    # A[j][c..c+3]
    vmovupd (%r11,%rdi,8), %ymm4    # x[c..c+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdi,8)
    addq $4, %rdi
    jmp .L2_col_vec

.L2_col_tail:
    cmpq %r13, %rdi
    jge .L2_next_row
.L2_col_tail_loop:
    movsd (%r15,%rdi,8), %xmm3
    movsd (%r11,%rdi,8), %xmm4
    vfmadd231sd %xmm3, %xmm2, %xmm4
    movsd %xmm4, (%r11,%rdi,8)
    incq %rdi
    cmpq %r13, %rdi
    jl .L2_col_tail_loop

.L2_next_row:
    incq %rax
    jmp .L2_row
.L2_done:

    # ========== Loop 3: x[i] += z[i] ==========
    xorl %eax, %eax
.L3_vec:
    cmpq %r14, %rax
    jge .L3_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec
.L3_tail:
    cmpq %r13, %rax
    jge .L3_done
.L3_tail_loop:
    movsd (%r11,%rax,8), %xmm2
    movsd (%r12,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .L3_tail_loop
.L3_done:

    # ========== Loop 4: w[i] += alpha * dot(A[i], x) ==========
    vbroadcastsd %xmm0, %ymm8       # alpha broadcast

    xorl %eax, %eax                 # i = 0
.L4_row:
    cmpq %r13, %rax
    jge .L4_done

    # r15 = &A[i][0]
    movq %rax, %r15
    imulq %r13, %r15
    leaq (%rsi,%r15,8), %r15

    vxorpd %ymm10, %ymm10, %ymm10   # vector accumulator
    vxorpd %xmm9, %xmm9, %xmm9       # scalar tail accumulator

    xorl %edi, %edi                 # j = 0
.L4_col_vec:
    cmpq %r14, %rdi
    jge .L4_col_tail
    vmovupd (%r15,%rdi,8), %ymm2
    vmovupd (%r11,%rdi,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm10, %ymm10
    addq $4, %rdi
    jmp .L4_col_vec

.L4_col_tail:
    cmpq %r13, %rdi
    jge .L4_reduce
.L4_col_tail_loop:
    movsd (%r15,%rdi,8), %xmm2
    movsd (%r11,%rdi,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm9, %xmm9
    incq %rdi
    cmpq %r13, %rdi
    jl .L4_col_tail_loop

.L4_reduce:
    vextractf128 $1, %ymm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm10
    vpermilpd $1, %xmm10, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vaddsd %xmm9, %xmm10, %xmm10

    movsd (%r10,%rax,8), %xmm2
    vfmadd231sd %xmm10, %xmm8, %xmm2
    movsd %xmm2, (%r10,%rax,8)

    incq %rax
    jmp .L4_row
.L4_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemver, .-gemver
