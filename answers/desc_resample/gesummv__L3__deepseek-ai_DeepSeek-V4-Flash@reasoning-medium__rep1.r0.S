.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into callee-saved registers
    movq  %rdi, %r12          # n
    movq  %rcx, %r13          # A
    movq  %r8,  %r14          # B
    movq  %r9,  %r15          # tmp

    # Stack arguments (after 6 pushes, original rsp+8 → rsp+56, rsp+16 → rsp+64)
    movq  56(%rsp), %rbx      # x
    movq  64(%rsp), %rbp      # y

    # Save alpha and beta in caller-saved XMM registers (xmm4, xmm5)
    vmovapd %xmm0, %xmm4      # alpha
    vmovapd %xmm1, %xmm5      # beta

    # row stride in bytes = n * 8
    movq  %r12, %r8
    shlq  $3, %r8

    # ------------------------------------------------------------------
    # First pass: tmp = A * x
    # ------------------------------------------------------------------
    xorq  %r10, %r10          # i = 0
    movq  %r13, %rdx          # row_ptr = A

.L_row_loop_A:
    cmpq  %r12, %r10
    jge   .L_done_A

    vxorpd %ymm0, %ymm0, %ymm0   # sum_vec = 0
    xorq  %r9, %r9               # j = 0

.L_col_loop_A:
    cmpq  %r12, %r9
    jge   .L_col_done_A

    leaq  4(%r9), %r11
    cmpq  %r12, %r11
    jg    .L_scalar_loop_A       # if j+4 > n, handle remainder

    # Vectorized 4 columns
    vmovupd (%rdx,%r9,8), %ymm1   # A[i][j..j+3]
    vmovupd (%rbx,%r9,8), %ymm2   # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .L_col_loop_A

.L_scalar_loop_A:
    cmpq  %r12, %r9
    jge   .L_col_done_A

    movsd (%rdx,%r9,8), %xmm1
    movsd (%rbx,%r9,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0            # accumulate in low lane
    incq  %r9
    jmp   .L_scalar_loop_A

.L_col_done_A:
    # Horizontal reduction of ymm0 → scalar in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    movsd  %xmm0, (%r15,%r10,8)   # tmp[i] = sum

    addq  %r8, %rdx               # row_ptr += stride
    incq  %r10
    jmp   .L_row_loop_A
.L_done_A:

    # ------------------------------------------------------------------
    # Second pass: y = alpha * tmp + beta * (B * x)
    # ------------------------------------------------------------------
    xorq  %r10, %r10              # i = 0
    movq  %r14, %rdx              # row_ptr = B

.L_row_loop_B:
    cmpq  %r12, %r10
    jge   .L_done_B

    vxorpd %ymm0, %ymm0, %ymm0   # sum_vec = 0
    xorq  %r9, %r9                # j = 0

.L_col_loop_B:
    cmpq  %r12, %r9
    jge   .L_col_done_B

    leaq  4(%r9), %r11
    cmpq  %r12, %r11
    jg    .L_scalar_loop_B

    vmovupd (%rdx,%r9,8), %ymm1   # B[i][j..j+3]
    vmovupd (%rbx,%r9,8), %ymm2   # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .L_col_loop_B

.L_scalar_loop_B:
    cmpq  %r12, %r9
    jge   .L_col_done_B

    movsd (%rdx,%r9,8), %xmm1
    movsd (%rbx,%r9,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %r9
    jmp   .L_scalar_loop_B

.L_col_done_B:
    # Horizontal reduction → dotB in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Load tmp[i], compute alpha*tmp[i] + beta*dotB
    movsd (%r15,%r10,8), %xmm1
    mulsd %xmm4, %xmm1            # alpha * tmp[i]
    mulsd %xmm5, %xmm0            # beta * dotB
    addsd %xmm0, %xmm1            # result
    movsd %xmm1, (%rbp,%r10,8)    # y[i] = result

    addq  %r8, %rdx               # row_ptr += stride
    incq  %r10
    jmp   .L_row_loop_B
.L_done_B:

    # Restore callee-saved registers and return
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

.size gesummv, .-gesummv
