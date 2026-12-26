.section .text
.globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m
# rsi = n
# rdx = A
# rcx = s
# r8 = q
# r9 = p
# r10 = r (from stack at rbp+16 due to SysV calling convention, but actually r10 from the 6th arg)

# Actually, in System V x86-64 calling convention:
# First 6 integer args: rdi, rsi, rdx, rcx, r8, r9
# Additional args: stack

# So:
# rdi = m
# rsi = n
# rdx = A
# rcx = s
# r8 = q
# r9 = p
# r10 = r (6th argument, but passed via rax or stack)

# Wait, 7th argument would be on stack. Let me check: we have 7 arguments total.
# Arguments in order: m, n, A, s, q, p, r
# That's 7 arguments. First 6 go in rdi, rsi, rdx, rcx, r8, r9
# The 7th (r) goes on the stack at offset 8 from rsp when entering the function

bicg:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # r10 = r (at rbp+16)
    
    mov 16(%rbp), %r10      # r10 = r (7th argument from stack)
    
    # m is in rdi, n is in rsi
    # We need to compute:
    # s = A^T * r  (m-element result)
    # q = A * p    (n-element result)
    
    # First, initialize s to zeros
    xor %r11, %r11          # r11 = 0 (loop counter for s initialization)
    cmp %rdi, %r11
    jge .init_s_done
.init_s_loop:
    movsd $0.0, (%rcx, %r11, 8)  # s[i] = 0.0
    add $1, %r11
    cmp %rdi, %r11
    jl .init_s_loop
    
.init_s_done:
    # Initialize q to zeros
    xor %r11, %r11          # r11 = 0
    cmp %rsi, %r11
    jge .init_q_done
.init_q_loop:
    movsd $0.0, (%r8, %r11, 8)   # q[i] = 0.0
    add $1, %r11
    cmp %rsi, %r11
    jl .init_q_loop
    
.init_q_done:
    # Now compute s = A^T * r
    # For each row i of A (0 to n-1):
    #   For each column j of A (0 to m-1):
    #     s[j] += A[i*m + j] * r[i]
    
    xor %r11, %r11          # r11 = i (row index for outer loop)
    cmp %rsi, %r11
    jge .compute_s_done
    
.compute_s_outer:
    # Load r[i]
    movsd (%r10, %r11, 8), %xmm0  # xmm0 = r[i]
    
    # Inner loop: j from 0 to m-1
    xor %r12, %r12          # r12 = j
    cmp %rdi, %r12
    jge .compute_s_inner_done
    
.compute_s_inner:
    # A[i*m + j] is at rdx + (i*m + j)*8
    mov %r11, %rax
    imul %rdi, %rax         # rax = i * m
    add %r12, %rax          # rax = i*m + j
    movsd (%rdx, %rax, 8), %xmm1  # xmm1 = A[i*m + j]
    
    # s[j] += A[i*m + j] * r[i]
    movsd (%rcx, %r12, 8), %xmm2  # xmm2 = s[j]
    mulsd %xmm0, %xmm1             # xmm1 = A[i*m + j] * r[i]
    addsd %xmm1, %xmm2             # xmm2 = s[j] + A[i*m + j] * r[i]
    movsd %xmm2, (%rcx, %r12, 8)   # s[j] = updated value
    
    add $1, %r12
    cmp %rdi, %r12
    jl .compute_s_inner
    
.compute_s_inner_done:
    add $1, %r11
    cmp %rsi, %r11
    jl .compute_s_outer
    
.compute_s_done:
    # Now compute q = A * p
    # For each row i of A (0 to n-1):
    #   q[i] = 0
    #   For each column j of A (0 to m-1):
    #     q[i] += A[i*m + j] * p[j]
    
    xor %r11, %r11          # r11 = i (row index)
    cmp %rsi, %r11
    jge .compute_q_done
    
.compute_q_outer:
    # Initialize accumulator for q[i]
    xorpd %xmm0, %xmm0     # xmm0 = 0.0
    
    # Inner loop: j from 0 to m-1
    xor %r12, %r12          # r12 = j
    cmp %rdi, %r12
    jge .compute_q_inner_done
    
.compute_q_inner:
    # A[i*m + j]
    mov %r11, %rax
    imul %rdi, %rax         # rax = i * m
    add %r12, %rax          # rax = i*m + j
    movsd (%rdx, %rax, 8), %xmm1  # xmm1 = A[i*m + j]
    
    # p[j]
    movsd (%r9, %r12, 8), %xmm2   # xmm2 = p[j]
    
    # accumulate: xmm0 += A[i*m + j] * p[j]
    mulsd %xmm2, %xmm1             # xmm1 = A[i*m + j] * p[j]
    addsd %xmm1, %xmm0             # xmm0 += xmm1
    
    add $1, %r12
    cmp %rdi, %r12
    jl .compute_q_inner
    
.compute_q_inner_done:
    # Store result in q[i]
    movsd %xmm0, (%r8, %r11, 8)
    
    add $1, %r11
    cmp %rsi, %r11
    jl .compute_q_outer
    
.compute_q_done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    pop %rbp
    ret
