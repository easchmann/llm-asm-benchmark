.globl gemver

.text
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save floating-point arguments
    subq    $24, %rsp
    vmovsd  %xmm0, 0(%rsp)        # alpha
    vmovsd  %xmm1, 8(%rsp)        # beta

    # After 6 pushq's (48 bytes) and subq $24:
    #   current rsp = rsp_entry - 72
    #   stack args at entry: 8=w, 16=x, 24=y, 32=z
    #   so at current rsp: 80=w, 88=x, 96=y, 104=z

    movq    80(%rsp), %rbx        # w
    movq    88(%rsp), %r15        # x
    movq    96(%rsp), %r10        # y
    movq    104(%rsp), %r11        # z

    movq    %rdi, %r12            # r12 = n

    # Register plan:
    #   rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    #   r10=y, r11=z, rbx=w, r15=x
    #   r12=n, r13/r14/rbp/rax = scratch

    # ================================================================
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    xorq    %r13, %r13            # i = 0

.L_loop1_i:
    cmpq    %r12, %r13
    jge     .L_loop1_done

    # row_ptr = A + i*n*8
    movq    %r13, %rax
    imulq   %r12, %rax
    leaq    (%rsi, %rax, 8), %rbp # row_ptr

    # Broadcast u1[i], u2[i] into ymm6/ymm7
    vmovsd  (%rdx, %r13, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmovsd  (%r8, %r13, 8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    xorq    %r14, %r14            # j = 0

.L_loop1_j_vec:
    movq    %r12, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .L_loop1_j_scalar

    vmovupd (%rbp, %r14, 8), %ymm2       # A[i][j..j+3]
    vmovupd (%rcx, %r14, 8), %ymm3       # v1[j..j+3]
    vmovupd (%r9, %r14, 8), %ymm4        # v2[j..j+3]
    vmulpd  %ymm3, %ymm6, %ymm3          # u1[i]*v1[j..j+3]
    vfmadd231pd %ymm4, %ymm7, %ymm3      # += u2[i]*v2[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp, %r14, 8)
    addq    $4, %r14
    jmp     .L_loop1_j_vec

.L_loop1_j_scalar:
    cmpq    %r12, %r14
    jge     .L_loop1_row_done

    vmovsd  (%rbp, %r14, 8), %xmm2
    vmovsd  (%rcx, %r14, 8), %xmm3
    vmovsd  (%r9, %r14, 8), %xmm4
    vmulsd  %xmm3, %xmm6, %xmm3
    vfmadd231sd %xmm4, %xmm7, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %r14, 8)
    addq    $1, %r14
    jmp     .L_loop1_j_scalar

.L_loop1_row_done:
    addq    $1, %r13
    jmp     .L_loop1_i

.L_loop1_done:

    # ================================================================
    # Loop 2&3: x[i] += beta * sum_j A[j][i]*y[j] + z[i]
    # ================================================================
    xorq    %r13, %r13            # i = 0

.L_loop2_i:
    cmpq    %r12, %r13
    jge     .L_loop2_done

    vxorpd  %ymm1, %ymm1, %ymm1   # sum = 0
    xorq    %r14, %r14            # j = 0

.L_loop2_j:
    cmpq    %r12, %r14
    jge     .L_loop2_acc

    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r13, %rax            # j*n + i
    vmovsd  (%rsi, %rax, 8), %xmm0        # A[j][i]
    vmovsd  (%r10, %r14, 8), %xmm3        # y[j]
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    addq    $1, %r14
    jmp     .L_loop2_j

.L_loop2_acc:
    # Reduce the sum properly - use only the lowest double in xmm1
    vmovsd  8(%rsp), %xmm3        # beta
    vmulsd  %xmm1, %xmm3, %xmm1   # beta * sum
    vmovsd  (%r15, %r13, 8), %xmm0  # x[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r11, %r13, 8), %xmm1  # z[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %r13, 8)

    addq    $1, %r13
    jmp     .L_loop2_i

.L_loop2_done:

    # ================================================================
    # Loop 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ================================================================
    xorq    %r13, %r13            # i = 0

.L_loop4_i:
    cmpq    %r12, %r13
    jge     .L_loop4_done

    movq    %r13, %rax
    imulq   %r12, %rax
    leaq    (%rsi, %rax, 8), %rbp # row_ptr

    vxorpd  %ymm0, %ymm0, %ymm0   # acc = 0
    xorq    %r14, %r14            # j = 0

.L_loop4_j_vec:
    movq    %r12, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .L_loop4_j_scalar

    vmovupd (%rbp, %r14, 8), %ymm2       # A[i][j..j+3]
    vmovupd (%r15, %r14, 8), %ymm3       # x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r14
    jmp     .L_loop4_j_vec

.L_loop4_j_scalar:
    cmpq    %r12, %r14
    jge     .L_loop4_acc

    vmovsd  (%rbp, %r14, 8), %xmm2   # A[i][j]
    vmovsd  (%r15, %r14, 8), %xmm3   # x[j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r14
    jmp     .L_loop4_j_scalar

.L_loop4_acc:
    # Reduce ymm0 (4 doubles) to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Low 64 bits of xmm0 now contain the total sum

    vmovsd  0(%rsp), %xmm1       # alpha
    vmulsd  %xmm0, %xmm1, %xmm0  # alpha * sum
    vmovsd  (%rbx, %r13, 8), %xmm1  # w[i]
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rbx, %r13, 8)

    addq    $1, %r13
    jmp     .L_loop4_i

.L_loop4_done:

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
