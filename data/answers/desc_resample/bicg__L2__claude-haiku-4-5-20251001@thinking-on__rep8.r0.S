.text
.globl bicg
.align 16
bicg:
    push %rbp
    mov %rsp, %rbp
    
    # First compute q = A * p
    xor %r10, %r10              # i = 0 (row counter)

.loop_q_rows:
    cmp %rsi, %r10              # if i >= n, break
    jge .done_q
    
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator = 0
    xor %r11, %r11              # j = 0 (column counter)

.loop_q_cols:
    cmp %rdi, %r11              # if j >= m, break
    jge .done_q_row
    
    # Load A[i*m + j]
    mov %r10, %rax
    imul %rdi, %rax             # rax = i * m
    add %r11, %rax              # rax = i*m + j
    vmovsd (%rdx, %rax, 8), %xmm1
    
    # Load p[j] and multiply
    vmovsd (%r9, %r11, 8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r11
    jmp .loop_q_cols

.done_q_row:
    # Store q[i]
    vmovsd %xmm0, (%r8, %r10, 8)
    inc %r10
    jmp .loop_q_rows

.done_q:
    # Now compute s = A^T * r
    xor %r10, %r10              # i = 0 (column counter)

.loop_s_cols:
    cmp %rdi, %r10              # if i >= m, break
    jge .done_s
    
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator = 0
    xor %r11, %r11              # j = 0 (row counter)

.loop_s_rows:
    cmp %rsi, %r11              # if j >= n, break
    jge .done_s_col
    
    # Load A[j*m + i]
    mov %r11, %rax
    imul %rdi, %rax             # rax = j * m
    add %r10, %rax              # rax = j*m + i
    vmovsd (%rdx, %rax, 8), %xmm1
    
    # Load r[j] and multiply
    mov 16(%rbp), %rax          # rax = r pointer (7th argument)
    vmovsd (%rax, %r11, 8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r11
    jmp .loop_s_rows

.done_s_col:
    # Store s[i]
    vmovsd %xmm0, (%rcx, %r10, 8)
    inc %r10
    jmp .loop_s_cols

.done_s:
    pop %rbp
    ret
