.globl mvt
.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Arguments (System V AMD64 ABI):
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

mvt:
    push    %rbx
    push    %r12
    push    %r13
    
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A
    
    mov     %rdi, %r12        # r12 = n
    mov     %rsi, %r13        # r13 = x1
    
    # First compute x1 = x1 + A * y_1
    xor     %rbx, %rbx        # i = 0
    
.loop_x1:
    cmp     %r12, %rbx        # if (i >= n) exit loop
    jge     .end_x1_loop
    
    # Load x1[i]
    vmovsd  (%r13,%rbx,8), %xmm0
    
    # Compute dot product of row i of A with y_1
    vxorpd  %xmm1, %xmm1, %xmm1  # accumulator = 0
    xor     %rax, %rax        # j = 0
    
.loop_x1_inner:
    cmp     %r12, %rax        # if (j >= n) exit inner loop
    jge     .end_x1_inner
    
    # A[i*n + j] is at address r9 + (i*n + j)*8
    mov     %rbx, %r10
    imul    %r12, %r10        # r10 = i*n
    add     %rax, %r10        # r10 = i*n + j
    vmovsd  (%r9,%r10,8), %xmm2
    
    # y_1[j]
    vmovsd  (%rcx,%rax,8), %xmm3
    
    # Accumulate: xmm1 += xmm2 * xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    
    inc     %rax
    jmp     .loop_x1_inner
    
.end_x1_inner:
    # Add accumulated sum to x1[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rbx,8)
    
    inc     %rbx
    jmp     .loop_x1
    
.end_x1_loop:
    
    # Now compute x2 = x2 + A^T * y_2
    # A^T[i][j] = A[j][i]
    xor     %rbx, %rbx        # i = 0
    
.loop_x2:
    cmp     %r12, %rbx        # if (i >= n) exit loop
    jge     .end_x2_loop
    
    # Load x2[i]
    vmovsd  (%rdx,%rbx,8), %xmm0
    
    # Compute dot product of row i of A^T with y_2
    # This is column i of A dotted with y_2
    vxorpd  %xmm1, %xmm1, %xmm1  # accumulator = 0
    xor     %rax, %rax        # j = 0
    
.loop_x2_inner:
    cmp     %r12, %rax        # if (j >= n) exit inner loop
    jge     .end_x2_inner
    
    # A^T[i][j] = A[j][i] is at address r9 + (j*n + i)*8
    mov     %rax, %r10
    imul    %r12, %r10        # r10 = j*n
    add     %rbx, %r10        # r10 = j*n + i
    vmovsd  (%r9,%r10,8), %xmm2
    
    # y_2[j]
    vmovsd  (%r8,%rax,8), %xmm3
    
    # Accumulate: xmm1 += xmm2 * xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    
    inc     %rax
    jmp     .loop_x2_inner
    
.end_x2_inner:
    # Add accumulated sum to x2[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rbx,8)
    
    inc     %rbx
    jmp     .loop_x2
    
.end_x2_loop:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
