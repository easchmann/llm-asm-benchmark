.globl bicg
.type bicg, @function

bicg:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # stack: r (at rsp+8 after return address, or we need to get it differently)
    
    # In System V calling convention:
    # First 6 integer args: rdi, rsi, rdx, rcx, r8, r9
    # 7th arg (r): rsp+8 (after return address)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Get r from stack
    mov 40(%rbp), %r10      # r pointer
    
    # m = rdi, n = rsi, A = rdx, s = rcx, q = r8, p = r9, r = r10
    
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = s
    
    # Initialize s to zeros (m elements)
    xor %rax, %rax
    xor %rbx, %rbx
    cmp %r12, %rbx          # rbx = 0, compare with m
    jge .init_s_done
.init_s_loop:
    movsd %xmm0, (%r15, %rbx, 8)
    add $1, %rbx
    cmp %r12, %rbx
    jl .init_s_loop
.init_s_done:
    
    # Initialize q to zeros (n elements)
    xor %rbx, %rbx
    cmp %r13, %rbx          # rbx = 0, compare with n
    jge .init_q_done
.init_q_loop:
    movsd %xmm0, (%r8, %rbx, 8)
    add $1, %rbx
    cmp %r13, %rbx
    jl .init_q_loop
.init_q_done:
    
    # Compute q = A * p
    # q[i] = sum over j of A[i*m + j] * p[j]
    xor %rax, %rax          # rax = i (row index for q and A)
.loop_q_rows:
    cmp %r13, %rax          # i >= n?
    jge .loop_q_done
    
    movsd $0.0, %xmm0       # accumulator for q[i]
    xor %rbx, %rbx          # rbx = j (column index)
.loop_q_cols:
    cmp %r12, %rbx          # j >= m?
    jge .loop_q_cols_done
    
    # A[i*m + j] is at A + (i*m + j)*8
    mov %rax, %r11
    imul %r12, %r11         # r11 = i*m
    add %rbx, %r11          # r11 = i*m + j
    movsd (%r14, %r11, 8), %xmm1    # xmm1 = A[i*m + j]
    
    movsd (%r9, %rbx, 8), %xmm2     # xmm2 = p[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rbx
    jmp .loop_q_cols
    
.loop_q_cols_done:
    movsd %xmm0, (%r8, %rax, 8)     # q[i] = accumulator
    add $1, %rax
    jmp .loop_q_rows
    
.loop_q_done:
    
    # Compute s = A^T * r
    # s[j] = sum over i of A[i*m + j] * r[i]
    xor %rbx, %rbx          # rbx = j (column index for A, row index for s)
.loop_s_cols:
    cmp %r12, %rbx          # j >= m?
    jge .loop_s_done
    
    movsd $0.0, %xmm0       # accumulator for s[j]
    xor %rax, %rax          # rax = i (row index for A)
.loop_s_rows:
    cmp %r13, %rax          # i >= n?
    jge .loop_s_rows_done
    
    # A[i*m + j] is at A + (i*m + j)*8
    mov %rax, %r11
    imul %r12, %r11         # r11 = i*m
    add %rbx, %r11          # r11 = i*m + j
    movsd (%r14, %r11, 8), %xmm1    # xmm1 = A[i*m + j]
    
    movsd (%r10, %rax, 8), %xmm2    # xmm2 = r[i]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rax
    jmp .loop_s_rows
    
.loop_s_rows_done:
    movsd %xmm0, (%r15, %rbx, 8)    # s[j] = accumulator
    add $1, %rbx
    jmp .loop_s_cols
    
.loop_s_done:
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
