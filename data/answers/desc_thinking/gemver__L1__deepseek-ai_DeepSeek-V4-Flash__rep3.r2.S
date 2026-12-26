    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Arguments:
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta
    # %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    # 16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z

    movq    %rdi, %r15          # n (preserve)
    movq    %rsi, %rbx          # A
    movq    %rdx, %r12          # u1
    movq    %rcx, %r13          # v1
    movq    %r8,  %r14          # u2
    movq    %r9,  %rsi          # v2

    # Save pointers to stack for later use
    movq    16(%rbp), %rax
    movq    %rax, -8(%rbp)      # w
    movq    24(%rbp), %rax
    movq    %rax, -16(%rbp)     # x
    movq    32(%rbp), %rax
    movq    %rax, -24(%rbp)     # y
    movq    40(%rbp), %rax
    movq    %rax, -32(%rbp)     # z
    movq    %rsi, -40(%rbp)     # v2
    movq    %r13, -48(%rbp)     # v1

    movsd   %xmm0, -56(%rbp)    # alpha
    movsd   %xmm1, -64(%rbp)    # beta

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %r10d, %r10d        # i = 0
.Lstep1_i:
    cmpq    %r10, %r15
    jge     .Lstep1_i_body
    jmp     .Lstep1_done
.Lstep1_i_body:
    # Load u1[i], u2[i]
    movq    %r12, %rdi
    movsd   (%rdi,%r10,8), %xmm0    # u1[i]
    movq    %r14, %rdi
    movsd   (%rdi,%r10,8), %xmm1    # u2[i]
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Row pointer: A + i*n
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%rbx,%rax,8), %r11

    xorl    %r8d, %r8d          # j = 0
.Lstep1_j:
    cmpq    %r8, %r15
    jg      .Lstep1_j_body
    jmp     .Lstep1_j_done
.Lstep1_j_body:
    # Load v1[j], v2[j]
    movq    -48(%rbp), %rdi
    movsd   (%rdi,%r8,8), %xmm2     # v1[j]
    movq    -40(%rbp), %rdi
    movsd   (%rdi,%r8,8), %xmm3     # v2[j]

    # A[i][j] update
    movq    %r11, %rdi
    movsd   (%rdi,%r8,8), %xmm4     # A[i][j]
    mulsd   %xmm0, %xmm2            # u1[i]*v1[j]
    mulsd   %xmm1, %xmm3            # u2[i]*v2[j]
    addsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi,%r8,8)

    incq    %r8
    jmp     .Lstep1_j
.Lstep1_j_done:
    incq    %r10
    jmp     .Lstep1_i
.Lstep1_done:

    # Step 2: x[i] = x[i] + beta * sum_j A[j][i]*y[j] + z[i]
    movsd   -64(%rbp), %xmm6    # beta
    xorl    %r10d, %r10d        # i = 0
.Lstep2_i:
    cmpq    %r10, %r15
    jge     .Lstep2_i_body
    jmp     .Lstep2_done
.Lstep2_i_body:
    xorpd   %xmm7, %xmm7        # sum = 0
    xorl    %r11d, %r11d        # j = 0
.Lstep2_j:
    cmpq    %r11, %r15
    jg      .Lstep2_j_body
    jmp     .Lstep2_j_done
.Lstep2_j_body:
    # A[j][i] = A[j*n + i]
    movq    %r11, %rax
    imulq   %r15, %rax
    addq    %r10, %rax
    movq    %rbx, %rdi
    movsd   (%rdi,%rax,8), %xmm0    # A[j][i]
    movq    -24(%rbp), %rdi
    movsd   (%rdi,%r11,8), %xmm1    # y[j]
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm7
    incq    %r11
    jmp     .Lstep2_j
.Lstep2_j_done:
    mulsd   %xmm6, %xmm7        # beta * sum
    movq    -16(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm0    # x[i]
    addsd   %xmm0, %xmm7
    movq    -32(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm1    # z[i]
    addsd   %xmm1, %xmm7
    movq    -16(%rbp), %rdi
    movsd   %xmm7, (%rdi,%r10,8)

    incq    %r10
    jmp     .Lstep2_i
.Lstep2_done:

    # Step 3: w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
    movsd   -56(%rbp), %xmm6    # alpha
    xorl    %r10d, %r10d        # i = 0
.Lstep3_i:
    cmpq    %r10, %r15
    jge     .Lstep3_i_body
    jmp     .Lstep3_done
.Lstep3_i_body:
    xorpd   %xmm7, %xmm7        # sum = 0
    xorl    %r11d, %r11d        # j = 0
.Lstep3_j:
    cmpq    %r11, %r15
    jg      .Lstep3_j_body
    jmp     .Lstep3_j_done
.Lstep3_j_body:
    movq    %r10, %rax
    imulq   %r15, %rax
    addq    %r11, %rax
    movq    %rbx, %rdi
    movsd   (%rdi,%rax,8), %xmm0    # A[i][j]
    movq    -16(%rbp), %rdi
    movsd   (%rdi,%r11,8), %xmm1    # x[j]
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm7
    incq    %r11
    jmp     .Lstep3_j
.Lstep3_j_done:
    mulsd   %xmm6, %xmm7        # alpha * sum
    movq    -8(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm0    # w[i]
    addsd   %xmm0, %xmm7
    movq    -8(%rbp), %rdi
    movsd   %xmm7, (%rdi,%r10,8)

    incq    %r10
    jmp     .Lstep3_i
.Lstep3_done:

    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
