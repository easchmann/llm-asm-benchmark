.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r (7th arg on stack)

bicg:
    # Read 7th argument before modifying stack
    mov 8(%rsp), %r10       # r10 = r (7th argument)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    xor %r11, %r11          # r11 = counter for s initialization
    
.init_loop:
    cmp %r11, %rdi
    jge .init_done
    movsd %xmm0, (%rcx, %r11, 8)
    inc %r11
    jmp .init_loop
    
.init_done:
    # Now process each row i from 0 to n-1
    xor %r11, %r11          # r11 = i (row counter)
    
.row_loop:
    cmp %r11, %rsi
    jge .done
    
    # Load r[i]
    movsd (%r10, %r11, 8), %xmm15  # r[i] in xmm15
    
    # Compute q[i] = sum over j of A[i][j] * p[j]
    # A[i][j] is at A + i*m*8 + j*8
    xorpd %xmm0, %xmm0       # accumulator for q[i]
    
    mov %r11, %rax          # rax = i
    imul %rdi, %rax         # rax = i * m (row offset in elements)
    lea (%rdx, %rax, 8), %r12  # r12 = pointer to A[i][0]
    
    xor %r13, %r13          # r13 = j (column counter)
    
.col_loop_q:
    cmp %r13, %rdi
    jge .col_loop_q_done
    
    # Load A[i][j] and p[j], multiply and accumulate
    movsd (%r12, %r13, 8), %xmm1   # A[i][j]
    movsd (%r9, %r13, 8), %xmm2    # p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r13
    jmp .col_loop_q
    
.col_loop_q_done:
    # Store q[i]
    movsd %xmm0, (%r8, %r11, 8)
    
    # Now update s: for each column j, s[j] += r[i] * A[i][j]
    xor %r13, %r13          # r13 = j (column counter)
    
.col_loop_s:
    cmp %r13, %rdi
    jge .col_loop_s_done
    
    # Load A[i][j]
    movsd (%r12, %r13, 8), %xmm1   # A[i][j]
    
    # Compute r[i] * A[i][j]
    mulsd %xmm15, %xmm1    # r[i] * A[i][j]
    
    # Load current s[j] and add
    movsd (%rcx, %r13, 8), %xmm2
    addsd %xmm1, %xmm2
    
    # Store updated s[j]
    movsd %xmm2, (%rcx, %r13, 8)
    
    inc %r13
    jmp .col_loop_s
    
.col_loop_s_done:
    inc %r11
    jmp .row_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
