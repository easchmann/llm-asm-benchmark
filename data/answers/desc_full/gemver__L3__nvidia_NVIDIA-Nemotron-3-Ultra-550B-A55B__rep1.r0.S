.text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers and set up frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate 16 bytes on stack for alpha and beta
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)        # save alpha
    vmovsd  %xmm1, 8(%rsp)       # save beta

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # Stack: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z

    movq    %rdi, %rbx           # rbx = n

    # Load y and z into callee-saved registers (we'll restore them at the end)
    movq    32(%rbp), %r12       # r12 = y
    movq    40(%rbp), %r13       # r13 = z

    # Precompute n*8 and n rounded down to multiple of 4
    movq    %rbx, %r14
    salq    $3, %r14             # r14 = n * 8
    movq    %rbx, %r15
    andq    $-4, %r15            # r15 = n & ~3

    ################################################################
    # Step 1: A += u1 * v1^T + u2 * v2^T
    ################################################################
    movq    %rsi, %r11           # r11 = row_ptr (starts at A)
    xorl    %eax, %eax           # i = 0

.L_outer1:
    # Broadcast u1[i] and u2[i] to ymm0 and ymm1
    vmovsd  (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd  (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorl    %r10d, %r10d         # j = 0

.L_inner1_vec:
    cmpq    %r15, %r10
    jge     .L_inner1_scalar

    vmovupd (%rcx,%r10,8), %ymm2   # v1[j:j+4]
    vmovupd (%r9,%r10,8), %ymm3    # v2[j:j+4]
    vmovupd (%r11,%r10,8), %ymm4   # A[i*n + j : j+4]

    vmulpd  %ymm2, %ymm0, %ymm5    # ymm5 = u1_i * v1
    vmulpd  %ymm3, %ymm1, %ymm2    # ymm2 = u2_i * v2 (reuse ymm2)
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r10,8)

    addq    $4, %r10
    jmp     .L_inner1_vec

.L_inner1_scalar:
    cmpq    %rbx, %r10
    jge     .L_outer1_next

    vmovsd  (%rcx,%r10,8), %xmm2
    vmovsd  (%r9,%r10,8), %xmm3
    vmovsd  (%r11,%r10,8), %xmm4
    vmulsd  %xmm2, %xmm0, %xmm5    # xmm0 = u1_i (low 64 of ymm0)
    vmulsd  %xmm3, %xmm1, %xmm2    # xmm1 = u2_i
    vaddsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r10,8)

    incq    %r10
    jmp     .L_inner1_scalar

.L_outer1_next:
    addq    %r14, %r11           # row_ptr += n*8
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_outer1

    ################################################################
    # Step 2: x += beta * A^T * y + z
    ################################################################
    movq    24(%rbp), %r11       # r11 = x
    # Broadcast beta to ymm5
    vmovsd  8(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5    # ymm5 = beta

    movq    %rsi, %r8            # r8 = row_ptr for A (starts at A)
    xorl    %eax, %eax           # j = 0

.L_outer2:
    # Load y[j], broadcast, multiply by beta -> ymm0 = beta * y_j
    vmovsd  (%r12,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0

    xorl    %r10d, %r10d         # i = 0

.L_inner2_vec:
    cmpq    %r15, %r10
    jge     .L_inner2_scalar

    vmovupd (%r8,%r10,8), %ymm1   # A[j*n + i : i+4]
    vmovupd (%r11,%r10,8), %ymm2  # x[i : i+4]
    vmulpd  %ymm1, %ymm0, %ymm1   # beta*y_j * A_ji
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r10,8)

    addq    $4, %r10
    jmp     .L_inner2_vec

.L_inner2_scalar:
    cmpq    %rbx, %r10
    jge     .L_outer2_next

    vmovsd  (%r8,%r10,8), %xmm1
    vmovsd  (%r11,%r10,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm0 = beta*y_j (low 64 of ymm0)
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r10,8)

    incq    %r10
    jmp     .L_inner2_scalar

.L_outer2_next:
    addq    %r14, %r8            # row_ptr += n*8
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_outer2

    # Add z to x
    xorl    %r10d, %r10d
.L_addz_vec:
    cmpq    %r15, %r10
    jge     .L_addz_scalar
    vmovupd (%r13,%r10,8), %ymm0
    vmovupd (%r11,%r10,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r10,8)
    addq    $4, %r10
    jmp     .L_addz_vec

.L_addz_scalar:
    cmpq    %rbx, %r10
    jge     .L_step2_done
    vmovsd  (%r13,%r10,8), %xmm0
    vmovsd  (%r11,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%r10,8)
    incq    %r10
    jmp     .L_addz_scalar

.L_step2_done:

    ################################################################
    # Step 3: w += alpha * A * x
    ################################################################
    movq    16(%rbp), %r10       # r10 = w
    movq    %rsi, %r8            # r8 = row_ptr for A (starts at A)
    xorl    %eax, %eax           # i = 0

.L_outer3:
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator
    xorl    %r12d, %r12d          # j = 0 (reuse r12, y no longer needed)

.L_inner3_vec:
    cmpq    %r15, %r12
    jge     .L_inner3_hsum
    vmovupd (%r8,%r12,8), %ymm1
    vmovupd (%r11,%r12,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r12
    jmp     .L_inner3_vec

.L_inner3_hsum:
    # Horizontal sum of ymm0 -> xmm3
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm0, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3   # xmm3[0] = sum of 4 elements

.L_inner3_scalar:
    cmpq    %rbx, %r12
    jge     .L_inner3_done
    vmovsd  (%r8,%r12,8), %xmm1
    vmovsd  (%r11,%r12,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %r12
    jmp     .L_inner3_scalar

.L_inner3_done:
    # Multiply by alpha and add to w[i]
    vmovsd  (%rsp), %xmm0         # reload alpha
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)

    addq    %r14, %r8            # row_ptr += n*8
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_outer3

    ################################################################
    # Epilogue
    ################################################################
    addq    $16, %rsp            # deallocate alpha/beta
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
