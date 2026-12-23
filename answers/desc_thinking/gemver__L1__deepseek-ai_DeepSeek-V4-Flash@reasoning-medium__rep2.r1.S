    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp

    # Preserve arguments in callee-saved registers / local storage
    movq    %rdi, %rbx              # n
    movq    %rsi, %r12              # A
    movq    %rdx, %r13              # u1
    movq    %rcx, %r14              # v1
    vmovsd  %xmm0, 32(%rsp)         # alpha
    vmovsd  %xmm1, 40(%rsp)         # beta

    # Stack arguments (offsets after 6 pushes + 80 bytes)
    movq    136(%rsp), %r15         # u2
    movq    144(%rsp), %rbp         # v2
    movq    152(%rsp), %rax
    movq    %rax, 48(%rsp)          # w
    movq    160(%rsp), %rax
    movq    %rax, 56(%rsp)          # x
    movq    168(%rsp), %rax
    movq    %rax, 64(%rsp)          # y
    movq    176(%rsp), %rax
    movq    %rax, 72(%rsp)          # z

    # ------------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    movq    %rbx, %r9
    shlq    $3, %r9                 # stride = n * 8
    movq    %r12, %rdi              # A_ptr
    movq    %r13, %rsi              # u1_ptr
    movq    %r15, %rdx              # u2_ptr
    movq    %rbx, %rcx              # row counter

.L1_row:
    testq   %rcx, %rcx
    jz      .L1_done

    vmovsd  (%rsi), %xmm2           # u1[i]
    vmovsd  (%rdx), %xmm3           # u2[i]
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5

    movq    %rdi, %rax              # A row start
    movq    %r14, %r8               # v1_ptr
    movq    %rbp, %r11              # v2_ptr
    movq    %rbx, %r10              # j

.L1_inner:
    cmpq    $4, %r10
    jl      .L1_scalar

    vmovupd (%r8), %ymm0            # v1[j..j+3]
    vmovupd (%r11), %ymm1           # v2[j..j+3]
    vmovupd (%rax), %ymm2           # A[j..j+3]
    vmulpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)

    subq    $4, %r10
    addq    $32, %r8
    addq    $32, %r11
    addq    $32, %rax
    jmp     .L1_inner

.L1_scalar:
    testq   %r10, %r10
    jz      .L1_next_row

.L1_scalar_loop:
    vmovsd  (%r8), %xmm0
    vmovsd  (%r11), %xmm1
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    decq    %r10
    addq    $8, %r8
    addq    $8, %r11
    addq    $8, %rax
    jmp     .L1_scalar_loop

.L1_next_row:
    addq    %r9, %rdi               # A_ptr += stride
    addq    $8, %rsi                # u1_ptr++
    addq    $8, %rdx                # u2_ptr++
    decq    %rcx
    jmp     .L1_row

.L1_done:

    # ------------------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]  and  x[i] += z[i]
    # ------------------------------------------------------------------
    # First add z to x
    movq    56(%rsp), %rdi          # x_ptr
    movq    72(%rsp), %rsi          # z_ptr
    movq    %rbx, %rcx

.L2_addz:
    cmpq    $4, %rcx
    jl      .L2_addz_scalar
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    subq    $4, %rcx
    addq    $32, %rdi
    addq    $32, %rsi
    jmp     .L2_addz

.L2_addz_scalar:
    testq   %rcx, %rcx
    jz      .L2_beta
.L2_addz_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    decq    %rcx
    addq    $8, %rdi
    addq    $8, %rsi
    jmp     .L2_addz_scalar_loop

.L2_beta:
    # x[i] += beta * y[j] * A[j][i]  for all i, for every j
    movq    56(%rsp), %r8           # x_ptr
    movq    64(%rsp), %r9           # y_ptr
    movq    %r12, %r10              # A row pointer
    movq    %rbx, %r11              # j counter

.L2_outer:
    testq   %r11, %r11
    jz      .L2_done

    vmovsd  (%r9), %xmm0            # y[j]
    vmovsd  40(%rsp), %xmm1         # beta
    vmulsd  %xmm1, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm4

    movq    %r10, %rax              # row start
    movq    %r8, %rdi               # x copy
    movq    %rbx, %rcx              # i counter

.L2_inner:
    cmpq    $4, %rcx
    jl      .L2_inner_scalar

    vmovupd (%rdi), %ymm0           # x[i..i+3]
    vmovupd (%rax), %ymm1           # A[j][i..i+3]
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    subq    $4, %rcx
    addq    $32, %rdi
    addq    $32, %rax
    jmp     .L2_inner

.L2_inner_scalar:
    testq   %rcx, %rcx
    jz      .L2_inner_done

.L2_scalar_loop:
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    decq    %rcx
    addq    $8, %rdi
    addq    $8, %rax
    jmp     .L2_scalar_loop

.L2_inner_done:
    movq    %rbx, %rdx
    shlq    $3, %rdx                # stride = n * 8
    addq    %rdx, %r10              # next row
    addq    $8, %r9                 # y_ptr++
    decq    %r11
    jmp     .L2_outer

.L2_done:

    # ------------------------------------------------------------------
    # Step 3: w[i] += alpha * sum_j A[i][j] * x[j]
    # ------------------------------------------------------------------
    movq    48(%rsp), %r8           # w_ptr
    movq    56(%rsp), %r9           # x_ptr
    movq    %r12, %r10              # A row pointer
    movq    %rbx, %r11              # i counter

.L3_outer:
    testq   %r11, %r11
    jz      .L3_done

    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator
    vxorpd  %xmm4, %xmm4, %xmm4    # scalar accumulator

    movq    %r10, %rax              # row start
    movq    %r9, %rdx               # x_ptr copy
    movq    %rbx, %rcx              # j counter

.L3_inner:
    cmpq    $4, %rcx
    jl      .L3_inner_scalar

    vmovupd (%rax), %ymm1           # A[i][j..j+3]
    vmovupd (%rdx), %ymm2           # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    subq    $4, %rcx
    addq    $32, %rax
    addq    $32, %rdx
    jmp     .L3_inner

.L3_inner_scalar:
    testq   %rcx, %rcx
    jz      .L3_sum

.L3_scalar_loop:
    vmovsd  (%rax), %xmm1           # A[i][j]
    vmovsd  (%rdx), %xmm2           # x[j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .L3_scalar_loop

.L3_sum:
    # Reduce vector accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    # w[i] += alpha * sum
    vmovsd  (%r8), %xmm1
    vmovsd  32(%rsp), %xmm2         # alpha
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)

    # Advance pointers
    movq    %rbx, %rsi
    shlq    $3, %rsi                # stride = n * 8
    addq    %rsi, %r10              # next row
    addq    $8, %r8                 # w_ptr++
    decq    %r11
    jmp     .L3_outer

.L3_done:

    # Restore callee-saved registers
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
