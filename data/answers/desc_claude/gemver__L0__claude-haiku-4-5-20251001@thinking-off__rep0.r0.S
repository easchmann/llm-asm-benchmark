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
# rsp+8 = w
# rsp+16 = x
# rsp+24 = y
# rsp+32 = z

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    movsd %xmm0, -8(%rbp)    # Save alpha
    movsd %xmm1, -16(%rbp)   # Save beta
    mov %rsi, %r13           # r13 = A
    mov %rdx, %r14           # r14 = u1
    mov %rcx, %r15           # r15 = v1
    
    # Get additional parameters from stack
    mov 16(%rbp), %rbx       # rbx = w
    mov 24(%rbp), %r10       # r10 = x
    mov 32(%rbp), %r11       # r11 = y
    mov 40(%rbp), %rax       # rax = z
    
    # Save r8, r9 on stack
    push %r8                 # Save u2
    push %r9                 # Save v2
    
    cmp $0, %r12
    jle gemver_done
    
    # Phase 1: A = A + u1*v1^T + u2*v2^T
    xor %rbx, %rbx           # rbx = i counter
    
gemver_phase1_i:
    cmp %r12, %rbx
    jge gemver_phase2
    
    xor %rcx, %rcx           # rcx = j counter
    
gemver_phase1_j:
    cmp %r12, %rcx
    jge gemver_phase1_i_next
    
    # A[i*n + j] = A[i*n + j] + u1[i]*v1[j] + u2[i]*v2[j]
    mov %rbx, %rax
    imul %r12, %rax
    add %rcx, %rax           # rax = i*n + j
    
    # Load current A[i*n + j]
    movsd (%r13,%rax,8), %xmm2
    
    # Load u1[i]
    movsd (%r14,%rbx,8), %xmm3
    
    # Load v1[j]
    movsd (%r15,%rcx,8), %xmm4
    
    # Load u2[i]
    mov 8(%rbp), %r8
    movsd (%r8,%rbx,8), %xmm5
    
    # Load v2[j]
    mov 16(%rbp), %r9
    movsd (%r9,%rcx,8), %xmm6
    
    # Compute u1[i] * v1[j]
    mulsd %xmm4, %xmm3
    
    # Compute u2[i] * v2[j]
    mulsd %xmm6, %xmm5
    
    # Add to A[i*n + j]
    addsd %xmm3, %xmm2
    addsd %xmm5, %xmm2
    
    movsd %xmm2, (%r13,%rax,8)
    
    inc %rcx
    jmp gemver_phase1_j
    
gemver_phase1_i_next:
    inc %rbx
    jmp gemver_phase1_i
    
    # Phase 2: x = x + beta * A^T * y
gemver_phase2:
    xor %rbx, %rbx           # rbx = i counter
    
gemver_phase2_i:
    cmp %r12, %rbx
    jge gemver_phase3
    
    # Load x[i]
    mov 24(%rbp), %r10
    movsd (%r10,%rbx,8), %xmm2
    
    xor %rcx, %rcx           # rcx = j counter
    
gemver_phase2_j:
    cmp %r12, %rcx
    jge gemver_phase2_i_next
    
    # x[i] += beta * A[j*n + i] * y[j]
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax           # rax = j*n + i
    
    # Load A[j*n + i]
    movsd (%r13,%rax,8), %xmm3
    
    # Load y[j]
    mov 32(%rbp), %r11
    movsd (%r11,%rcx,8), %xmm4
    
    # Load beta
    movsd -16(%rbp), %xmm5
    
    # Compute beta * A[j*n + i] * y[j]
    mulsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp gemver_phase2_j
    
gemver_phase2_i_next:
    mov 24(%rbp), %r10
    movsd %xmm2, (%r10,%rbx,8)
    
    inc %rbx
    jmp gemver_phase2_i
    
    # Phase 3: x = x + z
gemver_phase3:
    xor %rbx, %rbx           # rbx = i counter
    
gemver_phase3_loop:
    cmp %r12, %rbx
    jge gemver_phase4
    
    mov 24(%rbp), %r10
    movsd (%r10,%rbx,8), %xmm2
    
    mov 40(%rbp), %rax
    movsd (%rax,%rbx,8), %xmm3
    
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r10,%rbx,8)
    
    inc %rbx
    jmp gemver_phase3_loop
    
    # Phase 4: w = w + alpha * A * x
gemver_phase4:
    xor %rbx, %rbx           # rbx = i counter
    
gemver_phase4_i:
    cmp %r12, %rbx
    jge gemver_done
    
    # Load w[i]
    mov 16(%rbp), %r8
    movsd (%r8,%rbx,8), %xmm2
    
    xor %rcx, %rcx           # rcx = j counter
    
gemver_phase4_j:
    cmp %r12, %rcx
    jge gemver_phase4_i_next
    
    # w[i] += alpha * A[i*n + j] * x[j]
    mov %rbx, %rax
    imul %r12, %rax
    add %rcx, %rax           # rax = i*n + j
    
    # Load A[i*n + j]
    movsd (%r13,%rax,8), %xmm3
    
    # Load x[j]
    mov 24(%rbp), %r10
    movsd (%r10,%rcx,8), %xmm4
    
    # Load alpha
    movsd -8(%rbp), %xmm5
    
    # Compute alpha * A[i*n + j] * x[j]
    mulsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp gemver_phase4_j
    
gemver_phase4_i_next:
    mov 16(%rbp), %r8
    movsd %xmm2, (%r8,%rbx,8)
    
    inc %rbx
    jmp gemver_phase4_i
    
gemver_done:
    pop %r9
    pop %r8
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
