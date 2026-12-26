.globl bicg
.type bicg, @function

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # rsp+8 = r (after return address)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = s
    mov %r8, %rbx           # rbx = q
    mov %r9, %r10           # r10 = p
    mov 16(%rbp), %r11      # r11 = r (7th argument)
    
    # Compute q = A * p
    # q[i] = sum over j of A[i*m + j] * p[j]
    xor %rax, %rax          # rax = i (row index)
.loop_q_rows:
    cmp %r13, %rax
    jge .loop_q_done
    
    xorpd %xmm0, %xmm0     # accumulator
    xor %rcx, %rcx          # rcx = j
.loop_q_cols:
    cmp %r12, %rcx
    jge .loop_q_cols_done
    
    mov %rax, %rdx
    imul %r12, %rdx         # rdx = i*m
    add %rcx, %rdx          # rdx = i*m + j
    movsd (%r14, %rdx, 8), %xmm1
    movsd (%r10, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rcx
    jmp .loop_q_cols
    
.loop_q_cols_done:
    movsd %xmm0, (%rbx, %rax, 8)
    add $1, %rax
    jmp .loop_q_rows
    
.loop_q_done:
    
    # Compute s = A^T * r
    # s[j] = sum over i of A[i*m + j] * r[i]
    xor %rcx, %rcx          # rcx = j
.loop_s_cols:
    cmp %r12, %rcx
    jge .loop_s_done
    
    xorpd %xmm0, %xmm0     # accumulator
    xor %rax, %rax          # rax = i
.loop_s_rows:
    cmp %r13, %rax
    jge .loop_s_rows_done
    
    mov %rax, %rdx
    imul %r12, %rdx         # rdx = i*m
    add %rcx, %rdx          # rdx = i*m + j
    movsd (%r14, %rdx, 8), %xmm1
    movsd (%r11, %rax, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rax
    jmp .loop_s_rows
    
.loop_s_rows_done:
    movsd %xmm0, (%r15, %rcx, 8)
    add $1, %rcx
    jmp .loop_s_cols
    
.loop_s_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
