    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=B, r9=tmp, rsp+8=x, rsp+16=y
    # Need to save: rbx, r12-r15 (callee-saved)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack

    # Load x and y pointers from stack
    movq    48(%rsp), %r12         # x
    movq    56(%rsp), %r13         # y

    # Convert alpha and beta to doubles (already in xmm0, xmm1)
    # but we want them in ymm registers for broadcasting
    vbroadcastsd %xmm0, %ymm10    # alpha broadcast
    vbroadcastsd %xmm1, %ymm11    # beta broadcast

    # Compute A*x into tmp (row by row)
    xorl    %r14d, %r14d          # row index = 0
    .p2align 4
L_ax_row:
    cmpq    %rdi, %r14
    jge     L_ax_done

    # ymm0 = sum for this row
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %r15d, %r15d          # column index = 0
    
    .p2align 4
L_ax_col:
    cmpq    %rdi, %r15
    jge     L_ax_row_done

    # Load A[i*n + j]
    movq    %r14, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax
    leaq    (%rcx,%rax,8), %rax   # address of A[i][j]
    vmovsd  (%rax), %xmm2         # low 8 bytes
    vbroadcastsd %xmm2, %ymm2     # broadcast

    # Load x[j]
    movq    (%r12,%r15,8), %rax   # x[j]
    vmovsd  -8(%r12,%r15,8), %xmm3 # already loaded, re-do simpler
    leaq    (%r12,%r15,8), %rax
    vmovsd  (%rax), %xmm3
    vbroadcastsd %xmm3, %ymm3

    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %r15
    jmp     L_ax_col

L_ax_row_done:
    # Store sum to tmp[row]
    vmovsd  %xmm0, (%r9,%r14,8)
    incq    %r14
    jmp     L_ax_row

L_ax_done:

    # Now y = alpha * tmp + beta * (B*x)
    xorl    %r14d, %r14d          # row index = 0
    .p2align 4
L_y_row:
    cmpq    %rdi, %r14
    jge     L_done

    # Load tmp[row] 
    vmovsd  (%r9,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm10, %ymm0, %ymm0  # alpha * tmp[row]

    # Compute B*x for this row
    vxorps  %ymm1, %ymm1, %ymm1   # sum = 0
    xorl    %r15d, %r15d          # col = 0

    .p2align 4
L_by_col:
    cmpq    %rdi, %r15
    jge     L_y_row_done

    # B[row*n + col]
    movq    %r14, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax
    leaq    (%r8,%rax,8), %rax
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # x[col]
    vmovsd  (%r12,%r15,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    incq    %r15
    jmp     L_by_col

L_y_row_done:
    vmulpd  %ymm11, %ymm1, %ymm1  # beta * (B*x)
    vaddpd  %ymm1, %ymm0, %ymm0   # alpha*Atmp + beta*Bx

    # Store result to y[row]
    vmovsd  %xmm0, (%r13,%r14,8)

    incq    %r14
    jmp     L_y_row

L_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gesummv, .-gesummv
