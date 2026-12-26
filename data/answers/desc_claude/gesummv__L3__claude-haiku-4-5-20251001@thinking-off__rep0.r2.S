.section .text
.globl gesummv

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = B
# rcx = tmp
# r8 = x
# r9 = y

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in registers
    mov %rdi, %r12        # r12 = n
    movsd %xmm0, %xmm14  # xmm14 = alpha (preserved across calls)
    movsd %xmm1, %xmm15  # xmm15 = beta (preserved across calls)
    mov %rsi, %r13        # r13 = A
    mov %rdx, %r14        # r14 = B
    # rcx = tmp (r8 has x, r9 has y)
    
    # Check if n <= 0
    cmp $0, %r12
    jle .done
    
    # First compute A*x, scale by alpha, store in tmp
    xor %rax, %rax        # i = 0
    
.loop_i:
    cmp %r12, %rax
    jge .compute_B
    
    # Compute dot product of row i of A with x
    xorpd %xmm2, %xmm2   # accumulator for A[i,:] * x
    xor %r10, %r10       # j = 0
    
.loop_j_A:
    cmp %r12, %r10
    jge .store_tmp
    
    # Load A[i*n + j]
    mov %rax, %r11
    imul %r12, %r11
    add %r10, %r11
    movsd (%r13,%r11,8), %xmm3
    
    # Load x[j]
    movsd (%r8,%r10,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop_j_A
    
.store_tmp:
    # Scale by alpha and store in tmp[i]
    mulsd %xmm14, %xmm2
    movsd %xmm2, (%rcx,%rax,8)
    
    inc %rax
    jmp .loop_i
    
.compute_B:
    # Now compute B*x, scale by beta, add to tmp and store in y
    xor %rax, %rax        # i = 0
    
.loop_i_B:
    cmp %r12, %rax
    jge .done
    
    # Compute dot product of row i of B with x
    xorpd %xmm2, %xmm2   # accumulator for B[i,:] * x
    xor %r10, %r10       # j = 0
    
.loop_j_B:
    cmp %r12, %r10
    jge .store_y
    
    # Load B[i*n + j]
    mov %rax, %r11
    imul %r12, %r11
    add %r10, %r11
    movsd (%r14,%r11,8), %xmm3
    
    # Load x[j]
    movsd (%r8,%r10,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop_j_B
    
.store_y:
    # Scale by beta
    mulsd %xmm15, %xmm2
    
    # Add tmp[i] (which is A*x*alpha[i])
    addsd (%rcx,%rax,8), %xmm2
    
    # Store in y[i]
    movsd %xmm2, (%r9,%rax,8)
    
    inc %rax
    jmp .loop_i_B
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
