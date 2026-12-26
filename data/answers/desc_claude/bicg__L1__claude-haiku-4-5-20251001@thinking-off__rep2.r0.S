.globl bicg
.text

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

bicg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Arguments:
    # rdi = m (number of columns)
    # rsi = n (number of rows)
    # rdx = A (matrix, row-major)
    # rcx = s (output vector of length m)
    # r8 = q (output vector of length n)
    # r9 = p (input vector of length m)
    # [rsp+48] = r (input vector of length n)
    
    mov r10, [rsp+48]  # r10 = r
    
    # Initialize s to 0
    mov r11, rdi       # r11 = m
    shl r11, 3         # r11 = m * 8 (bytes)
    xor rax, rax
    mov r12, rcx       # r12 = s pointer
    mov r13, r11       # r13 = m * 8
    
    # Clear s array: memset(s, 0, m * 8)
    cmp r11, 0
    je .clear_done
    xor r14, r14       # r14 = offset counter
    
.clear_loop:
    movq $0, (r12, r14, 1)
    add r14, 8
    cmp r14, r11
    jl .clear_loop
    
.clear_done:
    # Main loop: for each row i from 0 to n-1
    xor r14, r14       # r14 = row index i
    
.row_loop:
    cmp r14, rsi       # if i >= n, done
    jge .done
    
    # q[i] = sum over j of A[i][j] * p[j]
    xor r15, r15       # r15 = column index j
    movsd xmm0, [.zero_double]  # xmm0 = 0.0
    
.q_sum_loop:
    cmp r15, rdi       # if j >= m, done with this row
    jge .q_sum_done
    
    # Load A[i*m + j]
    mov rax, r14
    imul rax, rdi
    add rax, r15
    shl rax, 3         # rax = (i*m + j) * 8
    
    movsd xmm1, (rdx, rax, 1)  # xmm1 = A[i*m + j]
    movsd xmm2, (r9, r15, 8)   # xmm2 = p[j]
    
    mulsd xmm1, xmm2   # xmm1 = A[i*m + j] * p[j]
    addsd xmm0, xmm1   # accumulate
    
    inc r15
    jmp .q_sum_loop
    
.q_sum_done:
    # Store q[i]
    mov rax, r14
    shl rax, 3         # rax = i * 8
    movsd (r8, rax, 1), xmm0
    
    # Load r[i]
    mov rax, r14
    shl rax, 3         # rax = i * 8
    movsd xmm3, (r10, rax, 1)  # xmm3 = r[i]
    
    # For each column j, update s[j] += r[i] * A[i][j]
    xor r15, r15       # r15 = column index j
    
.s_update_loop:
    cmp r15, rdi       # if j >= m, done with updates for this row
    jge .s_update_done
    
    # Load A[i*m + j]
    mov rax, r14
    imul rax, rdi
    add rax, r15
    shl rax, 3         # rax = (i*m + j) * 8
    
    movsd xmm1, (rdx, rax, 1)  # xmm1 = A[i*m + j]
    movsd xmm2, xmm3            # xmm2 = r[i]
    
    mulsd xmm1, xmm2   # xmm1 = r[i] * A[i*m + j]
    
    # Load s[j]
    mov rax, r15
    shl rax, 3         # rax = j * 8
    movsd xmm4, (rcx, rax, 1)  # xmm4 = s[j]
    
    addsd xmm4, xmm1   # xmm4 = s[j] + r[i] * A[i*m + j]
    
    # Store s[j]
    movsd (rcx, rax, 1), xmm4
    
    inc r15
    jmp .s_update_loop
    
.s_update_done:
    inc r14
    jmp .row_loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .data
.align 8
.zero_double:
    .double 0.0
