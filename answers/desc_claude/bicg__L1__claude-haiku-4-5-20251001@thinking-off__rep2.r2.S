.globl bicg
.text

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
    
    # Arguments:
    # rdi = m (number of columns)
    # rsi = n (number of rows)
    # rdx = A (matrix, row-major)
    # rcx = s (output vector of length m)
    # r8 = q (output vector of length n)
    # r9 = p (input vector of length m)
    # [rsp+48] = r (input vector of length n)
    
    mov 48(%rsp), %r10  # r10 = r
    
    # Initialize s to 0
    xor %r11, %r11       # r11 = 0 (offset counter)
    
.clear_loop:
    cmp %rdi, %r11       # if offset >= m, done clearing
    jge .clear_done
    
    movq $0, (%rcx, %r11, 8)  # s[r11] = 0
    inc %r11
    jmp .clear_loop
    
.clear_done:
    # Main loop: for each row i from 0 to n-1
    xor %r14, %r14       # r14 = row index i
    
.row_loop:
    cmp %rsi, %r14       # if i >= n, done
    jge .done
    
    # q[i] = sum over j of A[i][j] * p[j]
    xor %r15, %r15       # r15 = column index j
    pxor %xmm0, %xmm0    # xmm0 = 0.0 (accumulator for q[i])
    
.q_sum_loop:
    cmp %rdi, %r15       # if j >= m, done with this row
    jge .q_sum_done
    
    # Load A[i*m + j]
    mov %r14, %rax
    imul %rdi, %rax      # rax = i * m
    add %r15, %rax       # rax = i * m + j
    movsd (%rdx, %rax, 8), %xmm1  # xmm1 = A[i*m + j]
    movsd (%r9, %r15, 8), %xmm2   # xmm2 = p[j]
    
    mulsd %xmm2, %xmm1   # xmm1 = A[i*m + j] * p[j]
    addsd %xmm1, %xmm0   # accumulate
    
    inc %r15
    jmp .q_sum_loop
    
.q_sum_done:
    # Store q[i]
    movsd %xmm0, (%r8, %r14, 8)
    
    # Load r[i]
    movsd (%r10, %r14, 8), %xmm3  # xmm3 = r[i]
    
    # For each column j, update s[j] += r[i] * A[i][j]
    xor %r15, %r15       # r15 = column index j
    
.s_update_loop:
    cmp %rdi, %r15       # if j >= m, done with updates for this row
    jge .s_update_done
    
    # Load A[i*m + j]
    mov %r14, %rax
    imul %rdi, %rax      # rax = i * m
    add %r15, %rax       # rax = i * m + j
    movsd (%rdx, %rax, 8), %xmm1  # xmm1 = A[i*m + j]
    
    mulsd %xmm3, %xmm1   # xmm1 = r[i] * A[i*m + j]
    
    # Load s[j], add to it, store back
    movsd (%rcx, %r15, 8), %xmm4  # xmm4 = s[j]
    addsd %xmm1, %xmm4   # xmm4 = s[j] + r[i] * A[i*m + j]
    movsd %xmm4, (%rcx, %r15, 8)  # store s[j]
    
    inc %r15
    jmp .s_update_loop
    
.s_update_done:
    inc %r14
    jmp .row_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
