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

    # Argument mapping (System V):
    #   rdi = n, xmm0 = alpha, xmm1 = beta,
    #   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
    #   stack: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z

    mov %rdi, %r12          # n
    vmovapd %xmm0, %xmm14   # alpha
    vmovapd %xmm1, %xmm15   # beta
    mov %rsi, %r13          # A
    mov %rdx, %r14          # u1
    mov %rcx, %r15          # v1
    mov %r8, %rbx           # u2
    mov %r9, %r8            # v2

    # Stage 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor %r10, %r10          # i = 0
.L1_outer:
    cmp %r12, %r10
    jge .L1_end

    # row = A + i*n
    mov %r10, %rax
    imul %r12, %rax
    shl $3, %rax
    add %r13, %rax
    mov %rax, %r9           # row pointer

    vbroadcastsd (%r14,%r10,8), %ymm0   # u1[i]
    vbroadcastsd (%rbx,%r10,8), %ymm1   # u2[i]

    xor %r11, %r11          # j = 0
.L1_vec:
    lea 4(%r11), %rcx
    cmp %r12, %rcx
    jg .L1_scalar
    vmovupd (%r9,%r11,8), %ymm2         # A
    vmovupd (%r15,%r11,8), %ymm3         # v1
    vmovupd (%r8,%r11,8),  %ymm4         # v2
    vmulpd %ymm0, %ymm3, %ymm3           # u1*v1
    vmulpd %ymm1, %ymm4, %ymm4           # u2*v2
    vaddpd %ymm3, %ymm2, %ymm2           # A + u1*v1
    vaddpd %ymm4, %ymm2, %ymm2           # + u2*v2
    vmovupd %ymm2, (%r9,%r11,8)
    add $4, %r11
    jmp .L1_vec

.L1_scalar:
    cmp %r12, %r11
    jge .L1_next
.L1_scalar_loop:
    vmovsd (%r9,%r11,8), %xmm2          # A
    vmovsd (%r15,%r11,8), %xmm3          # v1
    vmovsd (%r8,%r11,8),  %xmm4          # v2
    vmovsd (%r14,%r10,8), %xmm5          # u1[i]
    vmovsd (%rbx,%r10,8), %xmm6          # u2[i]
    vmulsd %xmm5, %xmm3, %xmm3
    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%r11,8)
    inc %r11
    cmp %r12, %r11
    jl .L1_scalar_loop
.L1_next:
    inc %r10
    jmp .L1_outer
.L1_end:

    # Load x and y for stages 2 and 3
    mov 24(%rbp), %r14      # x
    mov 32(%rbp), %r15      # y

    # Stage 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    xor %r11, %r11          # j = 0
.L2_outer:
    cmp %r12, %r11
    jge .L2_end

    # row = A + j*n
    mov %r11, %rax
    imul %r12, %rax
    shl $3, %rax
    add %r13, %rax
    mov %rax, %r8           # row pointer

    vmovsd (%r15,%r11,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0         # beta*y[j]
    vbroadcastsd %xmm0, %ymm0

    xor %r10, %r10          # i = 0
.L2_vec:
    lea 4(%r10), %rcx
    cmp %r12, %rcx
    jg .L2_scalar
    vmovupd (%r14,%r10,8), %ymm1        # x
    vmovupd (%r8,%r10,8),  %ymm2        # A[j*n+i]
    vmulpd %ymm0, %ymm2, %ymm2          # beta_yj*A
    vaddpd %ymm2, %ymm1, %ymm1          # x += beta_yj*A
    vmovupd %ymm1, (%r14,%r10,8)
    add $4, %r10
    jmp .L2_vec

.L2_scalar:
    cmp %r12, %r10
    jge .L2_next
.L2_scalar_loop:
    vmovsd (%r14,%r10,8), %xmm1         # x[i]
    vmovsd (%r8,%r10,8),  %xmm2         # A[j*n+i]
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%r10,8)
    inc %r10
    cmp %r12, %r10
    jl .L2_scalar_loop
.L2_next:
    inc %r11
    jmp .L2_outer
.L2_end:

    # Stage 3: x[i] += z[i]
    mov 40(%rbp), %r8       # z
    xor %r10, %r10
.L3_vec:
    lea 4(%r10), %rcx
    cmp %r12, %rcx
    jg .L3_scalar
    vmovupd (%r14,%r10,8), %ymm1        # x
    vmovupd (%r8,%r10,8),  %ymm2        # z
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)
    add $4, %r10
    jmp .L3_vec

.L3_scalar:
    cmp %r12, %r10
    jge .L3_end
.L3_scalar_loop:
    vmovsd (%r14,%r10,8), %xmm1         # x
    vmovsd (%r8,%r10,8),  %xmm2         # z
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%r10,8)
    inc %r10
    cmp %r12, %r10
    jl .L3_scalar_loop
.L3_end:

    # Stage 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    mov 16(%rbp), %r15      # w
    xor %r10, %r10          # i = 0
.L4_outer:
    cmp %r12, %r10
    jge .L4_end

    # row = A + i*n
    mov %r10, %rax
    imul %r12, %rax
    shl $3, %rax
    add %r13, %rax
    mov %rax, %r8           # row pointer

    vxorpd %ymm3, %ymm3, %ymm3          # vector accumulator = 0

    xor %r11, %r11          # j = 0
.L4_vec:
    lea 4(%r11), %rcx
    cmp %r12, %rcx
    jg .L4_reduce
    vmovupd (%r8,%r11,8),  %ymm1        # A
    vmovupd (%r14,%r11,8), %ymm2        # x
    vmulpd %ymm1, %ymm2, %ymm2          # A*x
    vaddpd %ymm2, %ymm3, %ymm3          # acc += A*x
    add $4, %r11
    jmp .L4_vec

.L4_reduce:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovapd %xmm3, %xmm0                # scalar part of sum

.L4_scalar_tail:
    cmp %r12, %r11
    jge .L4_scalar_done
.L4_scalar_loop:
    vmovsd (%r8,%r11,8),  %xmm1         # A
    vmovsd (%r14,%r11,8), %xmm2         # x
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0          # sum += A*x
    inc %r11
    cmp %r12, %r11
    jl .L4_scalar_loop

.L4_scalar_done:
    vmovsd (%r15,%r10,8), %xmm1         # w[i]
    vmulsd %xmm14, %xmm0, %xmm0         # alpha * sum
    vaddsd %xmm1, %xmm0, %xmm0          # + w[i]
    vmovsd %xmm0, (%r15,%r10,8)

    inc %r10
    jmp .L4_outer
.L4_end:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size gemver, .-gemver

.section .note.GNU-stack,"",@progbits
