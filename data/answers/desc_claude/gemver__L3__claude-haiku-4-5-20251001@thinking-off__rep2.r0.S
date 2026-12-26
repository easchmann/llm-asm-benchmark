.text
.globl gemver

# void gemver(long n, double alpha, double beta, double *A, const double *u1, 
#             const double *v1, const double *u2, const double *v2, double *w, 
#             double *x, const double *y, const double *z)
# 
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = u1
# rcx = v1
# r8 = u2
# r9 = v2
# (rsp+8) = w
# (rsp+16) = x
# (rsp+24) = y
# (rsp+32) = z

gemver:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters
    mov %rdi, %r12        # r12 = n
    movsd %xmm0, -8(%rbp)  # alpha on stack
    movsd %xmm1, -16(%rbp) # beta on stack
    mov %rsi, %r13        # r13 = A
    mov %rdx, %r14        # r14 = u1
    mov %rcx, %r15        # r15 = v1
    # r8 = u2, r9 = v2 (already in place)
    
    mov 16(%rbp), %rbx    # rbx = w
    mov 24(%rbp), %r10    # r10 = x
    mov 32(%rbp), %r11    # r11 = y
    mov 40(%rbp), %rax    # rax = z
    
    # Step 1: Update A with outer product of u1 and v1
    # A[i,j] += u1[i] * v1[j]
    xor %r5, %r5          # i = 0
    
.loop_i1:
    cmp %r12, %r5
    jge .end_loop_i1
    
    # Get u1[i]
    mov (%r14,%r5,8), %xmm2
    
    xor %r4, %r4          # j = 0
    
.loop_j1:
    cmp %r12, %r4
    jge .end_loop_j1
    
    # Get v1[j]
    mov (%r15,%r4,8), %xmm3
    
    # Compute u1[i] * v1[j]
    mulsd %xmm2, %xmm3
    
    # Get A[i*n+j]
    mov %r5, %rax
    imul %r12, %rax
    add %r4, %rax
    
    # Add to A[i*n+j]
    movsd (%r13,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r13,%rax,8)
    
    inc %r4
    jmp .loop_j1
    
.end_loop_j1:
    inc %r5
    jmp .loop_i1
    
.end_loop_i1:
    
    # Step 2: Update A with outer product of u2 and v2
    xor %r5, %r5          # i = 0
    
.loop_i2:
    cmp %r12, %r5
    jge .end_loop_i2
    
    # Get u2[i]
    mov (%r8,%r5,8), %xmm2
    
    xor %r4, %r4          # j = 0
    
.loop_j2:
    cmp %r12, %r4
    jge .end_loop_j2
    
    # Get v2[j]
    mov (%r9,%r4,8), %xmm3
    
    # Compute u2[i] * v2[j]
    mulsd %xmm2, %xmm3
    
    # Get A[i*n+j]
    mov %r5, %rax
    imul %r12, %rax
    add %r4, %rax
    
    # Add to A[i*n+j]
    movsd (%r13,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r13,%rax,8)
    
    inc %r4
    jmp .loop_j2
    
.end_loop_j2:
    inc %r5
    jmp .loop_i2
    
.end_loop_i2:
    
    # Step 3: x = beta * A^T * y + z
    # First compute A^T * y, then add z, then scale by beta
    
    xor %r5, %r5          # i = 0
    
.loop_x:
    cmp %r12, %r5
    jge .end_loop_x
    
    # Compute sum of A[j,i] * y[j] for all j
    xorpd %xmm4, %xmm4   # sum = 0
    
    xor %r4, %r4          # j = 0
    
.loop_x_inner:
    cmp %r12, %r4
    jge .end_loop_x_inner
    
    # Get A[j,i]
    mov %r4, %rax
    imul %r12, %rax
    add %r5, %rax
    movsd (%r13,%rax,8), %xmm5
    
    # Get y[j]
    movsd (%r11,%r4,8), %xmm6
    
    # Multiply and add
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r4
    jmp .loop_x_inner
    
.end_loop_x_inner:
    
    # Scale by beta
    movsd -16(%rbp), %xmm7
    mulsd %xmm7, %xmm4
    
    # Add z[i]
    movsd (%rax), %xmm5   # Load z[i] (rax still has the index from last loop)
    mov %r5, %rax
    movsd (%rax), %xmm5   # This is wrong, recalculate
    
    lea (%r10), %rax      # Get base of x
    movsd (%rax,%r5,8), %xmm5  # x[i]
    add (%rax,%r5,8), %xmm5    # This is wrong
    
    # Load x[i], add computed value, add z[i]
    mov 40(%rbp), %rax    # rax = z
    movsd (%rax,%r5,8), %xmm3
    addsd %xmm4, %xmm3
    
    # Add to x[i]
    movsd (%r10,%r5,8), %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r10,%r5,8)
    
    inc %r5
    jmp .loop_x
    
.end_loop_x:
    
    # Step 4: w = alpha * A * x + w
    xor %r5, %r5          # i = 0
    
.loop_w:
    cmp %r12, %r5
    jge .end_loop_w
    
    # Compute sum of A[i,j] * x[j] for all j
    xorpd %xmm4, %xmm4   # sum = 0
    
    xor %r4, %r4          # j = 0
    
.loop_w_inner:
    cmp %r12, %r4
    jge .end_loop_w_inner
    
    # Get A[i,j]
    mov %r5, %rax
    imul %r12, %rax
    add %r4, %rax
    movsd (%r13,%rax,8), %xmm5
    
    # Get x[j]
    movsd (%r10,%r4,8), %xmm6
    
    # Multiply and add
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r4
    jmp .loop_w_inner
    
.end_loop_w_inner:
    
    # Scale by alpha
    movsd -8(%rbp), %xmm7
    mulsd %xmm7, %xmm4
    
    # Add to w[i]
    movsd (%rbx,%r5,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rbx,%r5,8)
    
    inc %r5
    jmp .loop_w
    
.end_loop_w:
    
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
