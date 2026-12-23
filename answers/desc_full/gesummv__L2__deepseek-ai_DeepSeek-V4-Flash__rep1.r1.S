    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=alpha (xmm0), rdx=beta (xmm1), rcx=A, r8=B, r9=tmp
    # Stack after return address: [rsp+8]=x, [rsp+16]=y
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack to 16 bytes
    
    # After pushes: rsp was original_rsp - 48
    # x is at [rsp + 8 + 48] = [rsp+56]
    # y is at [rsp + 16 + 48] = [rsp+64]
    movq    56(%rsp), %r12         # x pointer
    movq    64(%rsp), %r13         # y pointer
    
    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm10     # alpha
    vbroadcastsd %xmm1, %ymm11     # beta
    
    # Compute A*x into tmp
    xorl    %r14d, %r14d           # row index = 0
L_ax_row:
    cmpq    %rdi, %r14
    jge     L_ax_done
    
    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0
    xorl    %r15d, %r15d           # col index = 0
    
L_ax_col:
    cmpq    %rdi, %r15
    jge     L_ax_row_done
    
    # Compute index i*n + j
    movq    %r14, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax
    
    # Load A[i*n + j]
    vmovsd  (%rcx,%rax,8), %xmm2
    # Load x[j]
    vmovsd  (%r12,%r15,8), %xmm3
    
    vmulpd  %xmm2, %xmm3, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    
    incq    %r15
    jmp     L_ax_col
    
L_ax_row_done:
    # Store tmp[row] = sum
    vmovsd  %xmm0, (%r9,%r14,8)
    incq    %r14
    jmp     L_ax_row
    
L_ax_done:
    # Compute y = alpha*tmp + beta*(B*x)
    xorl    %r14d, %r14d
    
L_y_row:
    cmpq    %rdi, %r14
    jge     L_done
    
    # Load tmp[row] and multiply by alpha
    vmovsd  (%r9,%r14,8), %xmm0
    vmulsd  %xmm0, %xmm10, %xmm0   # alpha * tmp[row]
    
    # Compute B*x for this row
    vxorpd  %xmm1, %xmm1, %xmm1
    xorl    %r15d, %r15d
    
L_by_col:
    cmpq    %rdi, %r15
    jge     L_y_row_done
    
    movq    %r14, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax
    
    vmovsd  (%r8,%rax,8), %xmm2    # B[i*n + j]
    vmovsd  (%r12,%r15,8), %xmm3   # x[j]
    
    vmulpd  %xmm2, %xmm3, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    
    incq    %r15
    jmp     L_by_col
    
L_y_row_done:
    vmulsd  %xmm1, %xmm11, %xmm1   # beta * (B*x)
    vaddsd  %xmm1, %xmm0, %xmm0    # alpha*Atmp + beta*Bx
    
    vmovsd  %xmm0, (%r13,%r14,8)   # y[i]
    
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
