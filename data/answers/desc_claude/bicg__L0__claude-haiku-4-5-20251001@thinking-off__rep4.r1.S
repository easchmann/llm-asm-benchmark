.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters
    mov %rdi, %r12       # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = s
    mov %r8, %rbx       # rbx = q
    mov %r9, %r10       # r10 = p
    mov 16(%rbp), %r11  # r11 = r (return address + old rbp = 16 bytes)
    
    # Initialize s to zero
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
init_s_loop:
    cmp %r12, %rax
    jge init_s_done
    movsd %xmm0, (%r15, %rax, 8)
    add $1, %rax
    jmp init_s_loop
    
init_s_done:
    # Main loop over i (rows)
    xor %rsi, %rsi      # rsi = i (loop counter)
    
main_loop_i:
    cmp %r13, %rsi
    jge main_loop_i_done
    
    # Initialize q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx, %rsi, 8)
    
    # Inner loop over j (columns)
    xor %rax, %rax      # rax = j
    
    # Load r[i]
    movsd (%r11, %rsi, 8), %xmm1  # xmm1 = r[i]
    
inner_loop_j:
    cmp %r12, %rax
    jge inner_loop_j_done
    
    # Calculate offset into A: A[i*m + j]
    mov %rsi, %rcx
    imul %r12, %rcx
    add %rax, %rcx      # rcx = i*m + j
    
    # Load A[i*m + j]
    movsd (%r14, %rcx, 8), %xmm2  # xmm2 = A[i*m + j]
    
    # Update s[j]: s[j] = s[j] + r[i] * A[i*m + j]
    movsd (%r15, %rax, 8), %xmm3  # xmm3 = s[j]
    movsd %xmm2, %xmm4            # xmm4 = A[i*m + j]
    mulsd %xmm1, %xmm4            # xmm4 = r[i] * A[i*m + j]
    addsd %xmm4, %xmm3            # xmm3 = s[j] + r[i] * A[i*m + j]
    movsd %xmm3, (%r15, %rax, 8)  # s[j] = xmm3
    
    # Update q[i]: q[i] = q[i] + A[i*m + j] * p[j]
    movsd (%rbx, %rsi, 8), %xmm5  # xmm5 = q[i]
    movsd (%r10, %rax, 8), %xmm6  # xmm6 = p[j]
    mulsd %xmm2, %xmm6            # xmm6 = A[i*m + j] * p[j]
    addsd %xmm6, %xmm5            # xmm5 = q[i] + A[i*m + j] * p[j]
    movsd %xmm5, (%rbx, %rsi, 8)  # q[i] = xmm5
    
    add $1, %rax
    jmp inner_loop_j
    
inner_loop_j_done:
    add $1, %rsi
    jmp main_loop_i
    
main_loop_i_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
