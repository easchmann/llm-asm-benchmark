    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp

    # Load stack arguments
    # After 6 pushes + subq $8 -> offset by 56 from entry
    movq    64(%rsp), %r10         # w
    movq    72(%rsp), %r11         # x
    movq    80(%rsp), %rbx         # y
    movq    88(%rsp), %r12         # z

    # Save alpha and beta in callee-saved xmm registers
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    # %rbp = n (element count)
    movq    %rdi, %rbp

    # %rdi = n * 8 (byte stride for rows)
    shlq    $3, %rdi

    # %r15 = n & ~3 (number of columns processed in vectorized part)
    movq    %rbp, %r15
    andq    $-4, %r15

    # ---------------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------------
    xorl    %r14d, %r14d            # row index i = 0
    movq    %rsi, %r13              # pointer to current row = A

.L1_outer:
    cmpq    %rbp, %r14              # if i >= n, done
    jge     .L1_done

    vbroadcastsd (%rdx,%r14,8), %ymm4   # u1[i] broadcast
    vbroadcastsd (%r8,%r14,8), %ymm5    # u2[i] broadcast

    xorl    %eax, %eax              # column index j = 0
    cmpq    %r15, %rax
    jge     .L1_tail

.L1_vec:
    vmovupd (%rcx,%rax,8), %ymm2    # v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm3     # v2[j..j+3]
    vmovupd (%r13,%rax,8), %ymm0    # A[i][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2     # u1[i]*v1
    vmulpd  %ymm5, %ymm3, %ymm3     # u2[i]*v2
    vaddpd  %ymm2, %ymm0, %ymm0     # A + u1*v1
    vaddpd  %ymm3, %ymm0, %ymm0     # (A+u1*v1)+u2*v2
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L1_vec

.L1_tail:
    cmpq    %rbp, %rax
    jge     .L1_next_row
.L1_scalar:
    movsd   (%rcx,%rax,8), %xmm0
    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm1
    addsd   (%r13,%rax,8), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    cmpq    %rbp, %rax
    jl      .L1_scalar

.L1_next_row:
    incq    %r14
    addq    %rdi, %r13              # move to next row: n*8 bytes
    jmp     .L1_outer
.L1_done:

    # ---------------- Step 2: x[i] += beta * sum_j A[j][i]*y[j] ----------------
    xorl    %eax, %eax              # i = 0
.L2_col:
    cmpq    %rbp, %rax
    jge     .L2_done

    xorl    %r14d, %r14d            # row index r = 0
    vxorpd  %xmm6, %xmm6, %xmm6     # sum = 0
    movq    %rsi, %r13              # reset row pointer to A

.L2_row:
    cmpq    %rbp, %r14
    jge     .L2_finish
    movsd   (%rbx,%r14,8), %xmm0    # y[r]
    mulsd   (%r13,%rax,8), %xmm0    # y[r] * A[r][i]
    addsd   %xmm0, %xmm6
    addq    %rdi, %r13              # next row: n*8 bytes
    incq    %r14
    jmp     .L2_row

.L2_finish:
    mulsd   %xmm13, %xmm6           # beta * sum
    addsd   (%r11,%rax,8), %xmm6    # x[i] += beta*sum
    movsd   %xmm6, (%r11,%rax,8)
    incq    %rax
    jmp     .L2_col
.L2_done:

    # ---------------- Step 3: x[i] += z[i] ----------------
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jge     .L3_tail
.L3_vec:
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L3_vec
.L3_tail:
    cmpq    %rbp, %rax
    jge     .L3_done
.L3_scalar:
    movsd   (%r12,%rax,8), %xmm0
    addsd   (%r11,%rax,8), %xmm0
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    cmpq    %rbp, %rax
    jl      .L3_scalar
.L3_done:

    # ---------------- Step 4: w[i] += alpha * sum_j A[i][j]*x[j] ----------------
    xorl    %r14d, %r14d            # row index i = 0
    movq    %rsi, %r13

.L4_outer:
    cmpq    %rbp, %r14
    jge     .L4_done

    xorl    %eax, %eax
    vxorpd  %ymm6, %ymm6, %ymm6     # sum = 0

    cmpq    %r15, %rax
    jge     .L4_tail
.L4_vec:
    vmovupd (%r13,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L4_vec

    # Reduce 4-lane sum
    vhaddpd %ymm6, %ymm6, %ymm6
    vperm2f128 $1, %ymm6, %ymm6, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6

.L4_tail:
    cmpq    %rbp, %rax
    jge     .L4_finish
.L4_scalar:
    movsd   (%r13,%rax,8), %xmm0
    mulsd   (%r11,%rax,8), %xmm0
    addsd   %xmm0, %xmm6
    incq    %rax
    cmpq    %rbp, %rax
    jl      .L4_scalar

.L4_finish:
    mulsd   %xmm12, %xmm6           # alpha * dot
    addsd   (%r10,%r14,8), %xmm6    # w[i] += alpha * dot
    movsd   %xmm6, (%r10,%r14,8)
    incq    %r14
    addq    %rdi, %r13              # next row
    jmp     .L4_outer
.L4_done:

    vzeroupper
    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemver, .-gemver
