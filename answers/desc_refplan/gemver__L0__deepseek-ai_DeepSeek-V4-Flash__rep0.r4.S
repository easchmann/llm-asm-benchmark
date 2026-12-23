.globl gemver
.text

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Stack layout after 6 pushes (48 bytes):
    # Original stack: [return addr][n][A][u1][v1][u2][v2][alpha][beta][w][x][y][z]
    # After pushes: w at rsp+56, x at rsp+64, y at rsp+72, z at rsp+80
    movq    56(%rsp), %r10      # w
    movq    64(%rsp), %r11      # x
    movq    72(%rsp), %rbx      # y
    movq    80(%rsp), %r12      # z

    # Store alpha and beta in xmm8, xmm9 (callee-saved registers)
    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # r13 = A base, rsi = row stride (n*8)
    movq    %rsi, %r13
    movq    %rdi, %rsi
    shlq    $3, %rsi            # rsi = n*8

    # r15 = n & -4  (vector count)
    movq    %rdi, %r15
    andq    $-4, %r15

    # rbp = v1 pointer (callee-saved)
    movq    %rcx, %rbp
    
    # rcx is now free to use as a general pointer
    # r8 = u2, r9 = v2 already
    # rdx = u1 remains

    # =============================================
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # =============================================
    xorq    %r14, %r14          # i = 0

.L1_row_start:
    cmpq    %rdi, %r14
    jge     .L1_done

    # Broadcast u1[i], u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Row pointer = A + i*stride
    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax

    # Columns in groups of 4
    xorl    %ecx, %ecx          # j = 0

.L1_col_vec:
    cmpq    %r15, %rcx
    jge     .L1_col_tail

    vmovupd (%rbp,%rcx,8), %ymm4   # v1[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5    # v2[j..j+3]

    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd (%rax,%rcx,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rax,%rcx,8)

    addq    $4, %rcx
    jmp     .L1_col_vec

.L1_col_tail:
    cmpq    %rdi, %rcx
    jge     .L1_col_done

    vmovsd  (%rbp,%rcx,8), %xmm4
    vmovsd  (%r9,%rcx,8), %xmm5
    vmulpd  %xmm2, %xmm4, %xmm4
    vmulpd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vaddsd  (%rax,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rcx,8)

    incq    %rcx
    jmp     .L1_col_tail

.L1_col_done:
    incq    %r14
    jmp     .L1_row_start

.L1_done:

    # =============================================
    # Loop 2: x += beta * A^T * y
    # =============================================
    xorq    %r14, %r14

.L2_row_start:
    cmpq    %rdi, %r14
    jge     .L2_done

    vmovsd  (%rbx,%r14,8), %xmm4
    vmulpd  %xmm9, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4

    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax          # &A[r][0]

    xorl    %ecx, %ecx

.L2_col_vec:
    cmpq    %r15, %rcx
    jge     .L2_col_tail

    vmovupd (%rax,%rcx,8), %ymm5
    vmovupd (%r11,%rcx,8), %ymm6
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rcx,8)

    addq    $4, %rcx
    jmp     .L2_col_vec

.L2_col_tail:
    cmpq    %rdi, %rcx
    jge     .L2_col_done

    vmovsd  (%rax,%rcx,8), %xmm5
    vmovsd  (%r11,%rcx,8), %xmm6
    vmulpd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rcx,8)

    incq    %rcx
    jmp     .L2_col_tail

.L2_col_done:
    incq    %r14
    jmp     .L2_row_start

.L2_done:

    # =============================================
    # Loop 3: x += z
    # =============================================
    xorl    %ecx, %ecx

.L3_vec:
    cmpq    %r15, %rcx
    jge     .L3_tail

    vmovupd (%r12,%rcx,8), %ymm4
    vmovupd (%r11,%rcx,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rcx,8)

    addq    $4, %rcx
    jmp     .L3_vec

.L3_tail:
    cmpq    %rdi, %rcx
    jge     .L3_done

    vmovsd  (%r12,%rcx,8), %xmm4
    vaddsd  (%r11,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rcx,8)

    incq    %rcx
    jmp     .L3_tail

.L3_done:

    # =============================================
    # Loop 4: w += alpha * A * x
    # =============================================
    xorq    %r14, %r14

.L4_row_start:
    cmpq    %rdi, %r14
    jge     .L4_done

    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax          # &A[i][0]

    vxorpd  %ymm6, %ymm6, %ymm6   # accumulator

    xorl    %ecx, %ecx

.L4_col_vec:
    cmpq    %r15, %rcx
    jge     .L4_col_tail

    vmovupd (%rax,%rcx,8), %ymm4
    vmovupd (%r11,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6

    addq    $4, %rcx
    jmp     .L4_col_vec

.L4_col_tail:
    cmpq    %rdi, %rcx
    jge     .L4_col_reduce

    vmovsd  (%rax,%rcx,8), %xmm4
    vmovsd  (%r11,%rcx,8), %xmm5
    vmulpd  %xmm4, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6

    incq    %rcx
    jmp     .L4_col_tail

.L4_col_reduce:
    # Horizontal sum of ymm6
    vperm2f128 $1, %ymm6, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vunpckhpd %ymm6, %ymm6, %ymm7
    vaddsd  %xmm7, %xmm6, %xmm6

    vmulpd  %xmm8, %xmm6, %xmm6
    vaddsd  (%r10,%r14,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r14,8)

    incq    %r14
    jmp     .L4_row_start

.L4_done:

    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
