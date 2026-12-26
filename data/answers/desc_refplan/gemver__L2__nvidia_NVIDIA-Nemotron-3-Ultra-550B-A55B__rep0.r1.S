.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (w, x, y, z) into registers
    movq    48(%rsp), %r10      # w
    movq    56(%rsp), %r11      # x
    movq    64(%rsp), %rbx      # y
    movq    72(%rsp), %r12      # z

    # Registers on entry:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2

    # Compute n & -4 for vector loop bounds
    movq    %rdi, %r15
    andq    $-4, %r15

    #------------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    #------------------------------------------------------------
    xorq    %r14, %r14          # row index i = 0
    movq    %rsi, %r13          # r13 = current row of A

.L_row_loop1:
    cmpq    %rdi, %r14
    jge     .L_step1_done

    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = u1[i]
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = u2[i]

    xorq    %rax, %rax          # column index j = 0

.L_col_loop1_vec:
    cmpq    %r15, %rax
    jge     .L_col_loop1_tail

    # Load v1[j:j+3], v2[j:j+3], A[i][j:j+3]
    vmovupd (%rcx,%rax,8), %ymm4    # v1
    vmovupd (%r9,%rax,8), %ymm5     # v2
    vmovupd (%r13,%rax,8), %ymm6    # A row

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm4, %ymm2, %ymm4
    vmulpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # Update A
    vaddpd  %ymm6, %ymm4, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .L_col_loop1_vec

.L_col_loop1_tail:
    cmpq    %rdi, %rax
    jge     .L_row1_next

    vmovsd  (%rcx,%rax,8), %xmm4    # v1[j]
    vmovsd  (%r9,%rax,8), %xmm5     # v2[j]
    vmovsd  (%r13,%rax,8), %xmm6    # A[i][j]

    vmulsd  %xmm2, %xmm4, %xmm4     # u1[i]*v1[j]
    vmulsd  %xmm3, %xmm5, %xmm5     # u2[i]*v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm6

    vmovsd  %xmm6, (%r13,%rax,8)

    incq    %rax
    jmp     .L_col_loop1_tail

.L_row1_next:
    leaq    (%r13,%rdi,8), %r13     # advance to next row (8*n bytes)
    incq    %r14
    jmp     .L_row_loop1

.L_step1_done:

    #------------------------------------------------------------
    # Step 2: x = x + beta * A^T * y
    #------------------------------------------------------------
    xorq    %r14, %r14          # row index r = 0
    movq    %rsi, %r13          # r13 = current row of A

.L_row_loop2:
    cmpq    %rdi, %r14
    jge     .L_step2_rows_done

    # t = beta * y[r] (broadcast)
    vmovsd  (%rbx,%r14,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * y[r]
    vbroadcastsd %xmm4, %ymm4       # ymm4 = t

    xorq    %rax, %rax

.L_col_loop2_vec:
    cmpq    %r15, %rax
    jge     .L_col_loop2_tail

    vmovupd (%r11,%rax,8), %ymm5    # x[c:c+3]
    vmovupd (%r13,%rax,8), %ymm6    # A[r][c:c+3]

    vmulpd  %ymm6, %ymm4, %ymm6     # t * A[r][c:c+3]
    vaddpd  %ymm5, %ymm6, %ymm5     # x += ...
    vmovupd %ymm5, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_col_loop2_vec

.L_col_loop2_tail:
    cmpq    %rdi, %rax
    jge     .L_row2_next

    vmovsd  (%r11,%rax,8), %xmm5    # x[c]
    vmovsd  (%r13,%rax,8), %xmm6    # A[r][c]
    vmulsd  %xmm4, %xmm6, %xmm6     # t * A[r][c]
    vaddsd  %xmm5, %xmm6, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)

    incq    %rax
    jmp     .L_col_loop2_tail

.L_row2_next:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L_row_loop2

.L_step2_rows_done:

    # Add z to x: x = x + z
    xorq    %rax, %rax

.L_add_z_vec:
    cmpq    %r15, %rax
    jge     .L_add_z_tail

    vmovupd (%r11,%rax,8), %ymm4
    vmovupd (%r12,%rax,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_add_z_vec

.L_add_z_tail:
    cmpq    %rdi, %rax
    jge     .L_step3_start

    vmovsd  (%r11,%rax,8), %xmm4
    vmovsd  (%r12,%rax,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .L_add_z_tail

    #------------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    #------------------------------------------------------------
.L_step3_start:
    xorq    %r14, %r14          # row index i = 0
    movq    %rsi, %r13          # r13 = current row of A

.L_row_loop3:
    cmpq    %rdi, %r14
    jge     .L_step3_done

    vxorpd  %ymm4, %ymm4, %ymm4   # vector accumulator = 0
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar tail accumulator = 0
    xorq    %rax, %rax

.L_col_loop3_vec:
    cmpq    %r15, %rax
    jge     .L_col_loop3_tail

    vmovupd (%r13,%rax,8), %ymm6    # A[i][j:j+3]
    vmovupd (%r11,%rax,8), %ymm7    # x[j:j+3]

    vmulpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    addq    $4, %rax
    jmp     .L_col_loop3_vec

.L_col_loop3_tail:
    cmpq    %rdi, %rax
    jge     .L_dot_reduce

    vmovsd  (%r13,%rax,8), %xmm6
    vmovsd  (%r11,%rax,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5     # accumulate tail in scalar

    incq    %rax
    jmp     .L_col_loop3_tail

.L_dot_reduce:
    # Horizontal sum of ymm4 (vector part)
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4     # add high 128 to low 128
    vhaddpd %xmm4, %xmm4, %xmm4     # sum the two doubles

    # Add tail accumulator
    vaddsd  %xmm5, %xmm4, %xmm4

    # Multiply by alpha and add to w[i]
    vmulsd  %xmm0, %xmm4, %xmm4     # alpha * dot
    vmovsd  (%r10,%r14,8), %xmm5    # w[i]
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13     # next row
    incq    %r14
    jmp     .L_row_loop3

.L_step3_done:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
