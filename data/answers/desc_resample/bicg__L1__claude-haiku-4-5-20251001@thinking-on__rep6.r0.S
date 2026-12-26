.globl bicg

bicg:
    # Arguments (System V AMD64 calling convention):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # [rsp + 8] = r (7th argument on stack)
    
    # Initialize s to 0
    xor %rax, %rax              # rax = loop counter for s
    xorpd %xmm0, %xmm0         # xmm0 = 0.0
    cmp %rdi, %rax              # check if counter < m
    jge .init_s_done
    
.init_s_loop:
    movsd %xmm0, (%rcx, %rax, 8)  # s[rax] = 0.0
    inc %rax
    cmp %rdi, %rax              # check if counter < m
    jl .init_s_loop
    
.init_s_done:
    # Process each row i of A
    xor %r10, %r10              # r10 = i (row counter)
    cmp %rsi, %r10              # check if i < n
    jge .row_loop_done
    
.row_loop:
    # Load r[i]
    mov 8(%rsp), %r11           # r11 = address of r array
    movsd (%r11, %r10, 8), %xmm1  # xmm1 = r[i]
    
    # Initialize accumulator for q[i]
    xorpd %xmm2, %xmm2         # xmm2 = 0.0 (accumulator for q[i])
    
    # Inner loop: process each column j
    xor %rax, %rax              # rax = j (column counter)
    cmp %rdi, %rax              # check if j < m
    jge .col_loop_done
    
.col_loop:
    # Compute index for A[i][j] = A[i*m + j]
    mov %r10, %r11              # r11 = i
    imul %rdi, %r11             # r11 = i * m
    add %rax, %r11              # r11 = i * m + j
    
    # Load A[i][j]
    movsd (%rdx, %r11, 8), %xmm3  # xmm3 = A[i][j]
    
    # Compute q[i] += A[i][j] * p[j]
    movsd (%r9, %rax, 8), %xmm4   # xmm4 = p[j]
    movsd %xmm3, %xmm5         # xmm5 = A[i][j] (preserve xmm3)
    mulsd %xmm4, %xmm5         # xmm5 = A[i][j] * p[j]
    addsd %xmm5, %xmm2         # xmm2 += A[i][j] * p[j]
    
    # Compute s[j] += r[i] * A[i][j]
    mulsd %xmm1, %xmm3         # xmm3 = r[i] * A[i][j]
    addsd (%rcx, %rax, 8), %xmm3  # xmm3 += s[j]
    movsd %xmm3, (%rcx, %rax, 8)  # s[j] = xmm3
    
    inc %rax
    cmp %rdi, %rax              # check if j < m
    jl .col_loop
    
.col_loop_done:
    # Store q[i] = xmm2
    movsd %xmm2, (%r8, %r10, 8)  # q[i] = xmm2
    
    inc %r10
    cmp %rsi, %r10              # check if i < n
    jl .row_loop
    
.row_loop_done:
    ret
