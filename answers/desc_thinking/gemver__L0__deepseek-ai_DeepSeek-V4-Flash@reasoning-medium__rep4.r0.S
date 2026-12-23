.text
.globl gemver
.type gemver, @function
gemver:
    # Prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    # Save arguments to stack
    mov %rdi, -8(%rbp)    # n
    mov %rdx, -16(%rbp)   # A
    mov %rcx, -24(%rbp)   # u1
    mov %r8, -32(%rbp)    # v1
    mov %r9, -40(%rbp)    # u2
    mov 16(%rbp), %rax
    mov %rax, -48(%rbp)   # v2
    mov 24(%rbp), %rax
    mov %rax, -56(%rbp)   # w
    mov 32(%rbp), %rax
    mov %rax, -64(%rbp)   # x
    mov 40(%rbp), %rax
    mov %rax, -72(%rbp)   # y
    mov 48(%rbp), %rax
    mov %rax, -80(%rbp)   # z

    # Save alpha, beta in callee-saved xmm regs (they are caller-saved, but we keep them)
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # Load n and pointers used throughout
    mov -8(%rbp), %r12    # n
    mov -16(%rbp), %r13   # A
    mov -24(%rbp), %r14   # u1
    mov -32(%rbp), %r15   # v1
    mov -40(%rbp), %rbx   # u2
    mov -48(%rbp), %r9    # v2

    # Stage 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor %r10, %r10        # i = 0
.L1_outer:
    cmp %r12, %r10
    jge .L1_end

    # row_base = A + i*n
    mov %r10, %rax
    imul %r12, %rax
    shl $3, %rax
    add %r13, %rax
    mov %rax, %r8

    # Broadcast u1[i], u2[i]
    vbroadcastsd (%r14,%r10,8), %ymm0   # t1
    vbroadcastsd (%rbx,%r10,8), %ymm1   # t2

    xor %r11, %r11        # j = 0
.L1_vec:
    lea 4(%r11), %rcx
    cmp %r12, %rcx
    jg .L1_scalar
    vmovupd (%r8,%r11,8), %ymm2         # A
    vmovupd (%r15,%r11,8), %ymm3         # v1
    vmovupd (%r9,%r11,8), %ymm4          # v2
    vfmadd231pd %ymm0, %ymm3, %ymm2      # A += t1*v1
    vfmadd231pd %ymm1, %ymm4, %ymm2      # A += t2*v2
    vmovupd %ymm2, (%r8,%r11,8)
    add $4, %r11
    jmp .L1_vec

.L1_scalar:
    cmp %r12, %r11
    jge .L1_next
.L1_scalar_loop:
    vmovsd (%r8,%r11,8), %xmm5          # A
    vmovsd (%r15,%r11,8), %xmm6          # v1
    vmovsd (%r9,%r11,8), %xmm7           # v2
    vmovsd (%r14,%r10,8), %xmm8          # u1
    vmovsd (%rbx,%r10,8), %xmm9          # u2
    vfmadd231sd %xmm8, %xmm6, %xmm5      # A += u1*v1
    vfmadd231sd %xmm9, %xmm7, %xmm5      # A += u2*v2
    vmovsd %xmm5, (%r8,%r11,8)
    inc %r11
    cmp %r12, %r11
    jl .L1_scalar_loop
.L1_next:
    inc %r10
    jmp .L1_outer
.L1_end:

    # Load x, y for stages 2 and 3
    mov -64(%rbp), %r14   # x
    mov -72(%rbp), %r15   # y

    # Stage 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    xor %r11, %r11        # j = 0
.L2_outer:
    cmp %r12, %r11
    jge .L2_end

    # row_base = A + j*n
    mov %r11, %rax
    imul %r12, %rax
    shl $3, %rax
    add %r13, %rax
    mov %rax, %r8

    # beta_yj = beta * y[j]
    vmovsd (%r15,%r11,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %r10, %r10        # i = 0
.L2_vec:
    lea 4(%r10), %rcx
    cmp %r12, %rcx
    jg .L2_scalar
    vmovupd (%r14,%r10,8), %ymm1         # x
    vmovupd (%r8,%r10,8), %ymm2          # A[j*n+i]
    vfmadd231pd %ymm0, %ymm2, %ymm1      # x += beta_yj * A
    vmovupd %ymm1, (%r14,%r10,8)
    add $4, %r10
    jmp .L2_vec

.L2_scalar:
    cmp %r12, %r10
    jge .L2_next
.L2_scalar_loop:
    vmovsd (%r14,%r10,8), %xmm1         # x[i]
    vmovsd (%r8,%r10,8), %xmm2          # A[j*n+i]
    vfmadd231sd %xmm0, %xmm2, %xmm1     # x[i] += beta_yj * A
    vmovsd %xmm1, (%r14,%r10,8)
    inc %r10
    cmp %r12, %r10
    jl .L2_scalar_loop
.L2_next:
    inc %r11
    jmp .L2_outer
.L2_end:

    # Stage 3: x[i] += z[i]
    mov -80(%rbp), %r9    # z
    xor %r10, %r10
.L3_vec:
    lea 4(%r10), %rcx
    cmp %r12, %rcx
    jg .L3_scalar
    vmovupd (%r14,%r10,8), %ymm1         # x
    vmovupd (%r9,%r10,8), %ymm2          # z
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)
    add $4, %r10
    jmp .L3_vec

.L3_scalar:
    cmp %r12, %r10
    jge .L3_end
.L3_scalar_loop:
    vmovsd (%r14,%r10,8), %xmm1
    vmovsd (%r9,%r10,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%r10,8)
    inc %r10
    cmp %r12, %r10
    jl .L3_scalar_loop
.L3_end:

    # Stage 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    mov -56(%rbp), %r9    # w
    xor %r10, %r10        # i = 0
.L4_outer:
    cmp %r12, %r10
    jge .L4_end

    # row_base = A + i*n
    mov %r10, %rax
    imul %r12, %rax
    shl $3, %rax
    add %r13, %rax
    mov %rax, %r8

    vxorpd %ymm3, %ymm3, %ymm3   # vector accumulator = 0

    xor %r11, %r11       # j = 0
.L4_vec:
    lea 4(%r11), %rcx
    cmp %r12, %rcx
    jg .L4_hadd
    vmovupd (%r8,%r11,8), %ymm1          # A
    vmovupd (%r14,%r11,8), %ymm2          # x
    vfmadd231pd %ymm1, %ymm2, %ymm3      # acc += A*x
    add $4, %r11
    jmp .L4_vec

.L4_hadd:
    # Horizontal add of ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm3, %xmm4, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd %xmm3, %xmm0   # scalar sum

    # Scalar tail for remaining j
.L4_scalar_tail:
    cmp %r12, %r11
    jge .L4_scalar_done
.L4_scalar_loop:
    vmovsd (%r8,%r11,8), %xmm1          # A
    vmovsd (%r14,%r11,8), %xmm2          # x
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0          # sum += A*x
    inc %r11
    cmp %r12, %r11
    jl .L4_scalar_loop

.L4_scalar_done:
    # w[i] += alpha * sum
    vmovsd (%r9,%r10,8), %xmm1          # w[i]
    vmulsd %xmm14, %xmm0, %xmm0         # alpha * sum
    vaddsd %xmm1, %xmm0, %xmm0          # w[i] + alpha*sum
    vmovsd %xmm0, (%r9,%r10,8)

    inc %r10
    jmp .L4_outer
.L4_end:

    # Epilogue
    vzeroupper
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size gemver, .-gemver
