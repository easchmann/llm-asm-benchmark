.globl bicg
bicg:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8 = q
    # %r9 = p
    # [%rsp + 8] = r (before any push)
    
    push %rbx
    push %r12
    
    # Now [%rsp + 24] = r
    mov 24(%rsp), %r10   # r pointer
    
    # First compute q = A * p
    xor %rbx, %rbx       # i = 0
    
loop_q:
    cmp %rsi, %rbx       # if i >= n, done
    jge q_done
    
    pxor %xmm0, %xmm0    # q[i] = 0.0
    
    xor %r12, %r12       # j = 0
    
loop_q_inner:
    cmp %rdi, %r12       # if j >= m, done
    jge q_row_done
    
    # Compute index for A[i*m + j]
    mov %rbx, %rax
    imul %rdi, %rax      # %rax = i * m
    add %r12, %rax       # %rax = i * m + j
    shl $3, %rax         # %rax = (i * m + j) * 8
    
    # Load A[i*m + j] and p[j]
    movsd (%rdx, %rax, 1), %xmm1  # %xmm1 = A[i*m + j]
    movsd (%r9, %r12, 8), %xmm2   # %xmm2 = p[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1        # %xmm1 = A[i*m + j] * p[j]
    addsd %xmm1, %xmm0        # %xmm0 += %xmm1
    
    inc %r12
    jmp loop_q_inner
    
q_row_done:
    # Store q[i]
    movsd %xmm0, (%r8, %rbx, 8)
    
    inc %rbx
    jmp loop_q
    
q_done:
    
    # Now compute s = A^T * r
    xor %r11, %r11       # j = 0
    
loop_s:
    cmp %rdi, %r11       # if j >= m, done
    jge s_done
    
    pxor %xmm0, %xmm0    # s[j] = 0.0
    
    xor %r12, %r12       # i = 0
    
loop_s_inner:
    cmp %rsi, %r12       # if i >= n, done
    jge s_col_done
    
    # Compute index for A[i*m + j]
    mov %r12, %rax
    imul %rdi, %rax      # %rax = i * m
    add %r11, %rax       # %rax = i * m + j
    shl $3, %rax         # %rax = (i * m + j) * 8
    
    # Load A[i*m + j] and r[i]
    movsd (%rdx, %rax, 1), %xmm1   # %xmm1 = A[i*m + j]
    movsd (%r10, %r12, 8), %xmm2   # %xmm2 = r[i]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1         # %xmm1 = A[i*m + j] * r[i]
    addsd %xmm1, %xmm0         # %xmm0 += %xmm1
    
    inc %r12
    jmp loop_s_inner
    
s_col_done:
    # Store s[j]
    movsd %xmm0, (%rcx, %r11, 8)
    
    inc %r11
    jmp loop_s
    
s_done:
    pop %r12
    pop %rbx
    ret
