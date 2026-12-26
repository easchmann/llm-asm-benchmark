    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12            # n
    movq %rdx, %r14            # A
    movq %rcx, %r15            # B

    movq %r12, %r13
    imulq %r13, %r13           # n^2

    movq %r12, %rbx
    shlq $3, %rbx              # n*8 (bytes)
    movq %r13, %rbp
    shlq $3, %rbp              # n^2*8 (bytes)

    movq %r12, %rdx
    subq $2, %rdx              # m = n-2

    vbroadcastsd .LC0(%rip), %ymm10   # 0.25
    vbroadcastsd .LC1(%rip), %ymm11   # 0.125

    movq %rdi, %r11            # tsteps

.L_tloop:
    testq %r11, %r11
    jz .L_done

    # ---------------- B = update(A) ----------------
    movq $1, %r8               # i = 1
.L_i_loop_B:
    cmpq %rdx, %r8
    jg .L_i_done_B
    movq %r8, %rax
    imulq %r13, %rax           # i*n^2
    movq %rax, %rcx            # offset_i

    movq $1, %r9               # j = 1
.L_j_loop_B:
    cmpq %rdx, %r9
    jg .L_j_done_B
    movq %r9, %rax
    imulq %r12, %rax           # j*n
    addq %rcx, %rax            # offset = i*n^2 + j*n
    leaq (%r14,%rax,8), %rsi   # A row pointer
    leaq (%r15,%rax,8), %rdi   # B row pointer

    movq $1, %r10              # k = 1
    cmpq $4, %rdx              # if m >= 4, use vector loop
    jl .L_k_scalar_B

.L_vector_loop_B:
    leaq 3(%r10), %rax         # k+3
    cmpq %rdx, %rax            # if k+3 > m, exit vector
    jg .L_end_vector_B

    vmovupd (%rsi,%r10,8), %ymm0      # A[i][j][k]
    vmovupd -8(%rsi,%r10,8), %ymm1    # A[i][j][k-1]
    vmovupd 8(%rsi,%r10,8), %ymm2     # A[i][j][k+1]

    movq %rsi, %rax
    subq %rbx, %rax
    vmovupd (%rax,%r10,8), %ymm3      # A[i][j-1][k]

    movq %rsi, %rax
    addq %rbx, %rax
    vmovupd (%rax,%r10,8), %ymm4      # A[i][j+1][k]

    movq %rsi, %rax
    subq %rbp, %rax
    vmovupd (%rax,%r10,8), %ymm5      # A[i-1][j][k]

    movq %rsi, %rax
    addq %rbp, %rax
    vmovupd (%rax,%r10,8), %ymm6      # A[i+1][j][k]

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7        # sum of six neighbours

    vmulpd %ymm0, %ymm10, %ymm0       # 0.25 * A[i][j][k]
    vmulpd %ymm7, %ymm11, %ymm7       # 0.125 * sum
    vaddpd %ymm0, %ymm7, %ymm0

    vmovupd %ymm0, (%rdi,%r10,8)      # B[i][j][k]

    addq $4, %r10
    jmp .L_vector_loop_B

.L_end_vector_B:
.L_k_scalar_B:
    cmpq %rdx, %r10
    jg .L_k_done_B

    vmovsd (%rsi,%r10,8), %xmm0
    vmovsd -8(%rsi,%r10,8), %xmm1
    vmovsd 8(%rsi,%r10,8), %xmm2

    movq %rsi, %rax
    subq %rbx, %rax
    vmovsd (%rax,%r10,8), %xmm3
    movq %rsi, %rax
    addq %rbx, %rax
    vmovsd (%rax,%r10,8), %xmm4
    movq %rsi, %rax
    subq %rbp, %rax
    vmovsd (%rax,%r10,8), %xmm5
    movq %rsi, %rax
    addq %rbp, %rax
    vmovsd (%rax,%r10,8), %xmm6

    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm4, %xmm8
    vaddsd %xmm5, %xmm6, %xmm9
    vaddsd %xmm7, %xmm8, %xmm7
    vaddsd %xmm7, %xmm9, %xmm7

    vmulsd %xmm10, %xmm0, %xmm0
    vmulsd %xmm11, %xmm7, %xmm7
    vaddsd %xmm0, %xmm7, %xmm0

    vmovsd %xmm0, (%rdi,%r10,8)

    incq %r10
    jmp .L_k_scalar_B

.L_k_done_B:
    incq %r9
    jmp .L_j_loop_B
.L_j_done_B:
    incq %r8
    jmp .L_i_loop_B
.L_i_done_B:

    # ---------------- A = update(B) ----------------
    movq $1, %r8               # i = 1
.L_i_loop_A:
    cmpq %rdx, %r8
    jg .L_i_done_A
    movq %r8, %rax
    imulq %r13, %rax
    movq %rax, %rcx

    movq $1, %r9               # j = 1
.L_j_loop_A:
    cmpq %rdx, %r9
    jg .L_j_done_A
    movq %r9, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r15,%rax,8), %rsi   # B row pointer (source)
    leaq (%r14,%rax,8), %rdi   # A row pointer (dest)

    movq $1, %r10
    cmpq $4, %rdx
    jl .L_k_scalar_A

.L_vector_loop_A:
    leaq 3(%r10), %rax
    cmpq %rdx, %rax
    jg .L_end_vector_A

    vmovupd (%rsi,%r10,8), %ymm0
    vmovupd -8(%rsi,%r10,8), %ymm1
    vmovupd 8(%rsi,%r10,8), %ymm2

    movq %rsi, %rax
    subq %rbx, %rax
    vmovupd (%rax,%r10,8), %ymm3
    movq %rsi, %rax
    addq %rbx, %rax
    vmovupd (%rax,%r10,8), %ymm4
    movq %rsi, %rax
    subq %rbp, %rax
    vmovupd (%rax,%r10,8), %ymm5
    movq %rsi, %rax
    addq %rbp, %rax
    vmovupd (%rax,%r10,8), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7

    vmulpd %ymm0, %ymm10, %ymm0
    vmulpd %ymm7, %ymm11, %ymm7
    vaddpd %ymm0, %ymm7, %ymm0

    vmovupd %ymm0, (%rdi,%r10,8)

    addq $4, %r10
    jmp .L_vector_loop_A

.L_end_vector_A:
.L_k_scalar_A:
    cmpq %rdx, %r10
    jg .L_k_done_A

    vmovsd (%rsi,%r10,8), %xmm0
    vmovsd -8(%rsi,%r10,8), %xmm1
    vmovsd 8(%rsi,%r10,8), %xmm2

    movq %rsi, %rax
    subq %rbx, %rax
    vmovsd (%rax,%r10,8), %xmm3
    movq %rsi, %rax
    addq %rbx, %rax
    vmovsd (%rax,%r10,8), %xmm4
    movq %rsi, %rax
    subq %rbp, %rax
    vmovsd (%rax,%r10,8), %xmm5
    movq %rsi, %rax
    addq %rbp, %rax
    vmovsd (%rax,%r10,8), %xmm6

    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm4, %xmm8
    vaddsd %xmm5, %xmm6, %xmm9
    vaddsd %xmm7, %xmm8, %xmm7
    vaddsd %xmm7, %xmm9, %xmm7

    vmulsd %xmm10, %xmm0, %xmm0
    vmulsd %xmm11, %xmm7, %xmm7
    vaddsd %xmm0, %xmm7, %xmm0

    vmovsd %xmm0, (%rdi,%r10,8)

    incq %r10
    jmp .L_k_scalar_A

.L_k_done_A:
    incq %r9
    jmp .L_j_loop_A
.L_j_done_A:
    incq %r8
    jmp .L_i_loop_A
.L_i_done_A:

    decq %r11
    jmp .L_tloop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.25
.LC1:
    .double 0.125
    .size heat3d, .-heat3d
