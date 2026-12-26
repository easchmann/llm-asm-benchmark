.globl bicg
.text

bicg:
    # Arguments:
    # rdi = m (number of columns)
    # rsi = n (number of rows)
    # rdx = A (pointer to matrix)
    # rcx = s (pointer to s array, output)
    # r8 = q (pointer to q array, output)
    # r9 = p (pointer to p array, input)
    # 8(%rsp) = r (pointer to r array, input)
    
    # Initialize s to 0
    test    %rdi, %rdi
    jle     .Ls_init_done
    
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
    
.Ls_init_loop:
    cmp     %rdi, %rax
    jge     .Ls_init_done
    movsd   %xmm0, (%rcx, %rax, 8)
    add     $1, %rax
    jmp     .Ls_init_loop
    
.Ls_init_done:
    # Check if n <= 0
    test    %rsi, %rsi
    jle     .Ldone
    
    # r10 = pointer to r array
    mov     8(%rsp), %r10
    # r11 = row index i
    xor     %r11, %r11
    
.Lrow_loop:
    cmp     %rsi, %r11
    jge     .Ldone
    
    # Compute address of row i: &A[i*m]
    mov     %r11, %rax
    imul    %rdi, %rax
    lea     (%rdx, %rax, 8), %rax
    
    # Compute q[i] = sum_j A[i][j] * p[j]
    xorpd   %xmm0, %xmm0
    xor     %rdx, %rdx
    
.Lq_loop:
    cmp     %rdi, %rdx
    jge     .Lq_loop_done
    
    movsd   (%rax, %rdx, 8), %xmm1
    movsd   (%r9, %rdx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    add     $1, %rdx
    jmp     .Lq_loop
    
.Lq_loop_done:
    movsd   %xmm0, (%r8, %r11, 8)
    
    # Load r[i]
    movsd   (%r10, %r11, 8), %xmm3
    
    # Update s array: for each j, s[j] += r[i] * A[i][j]
    xor     %rdx, %rdx
    
.Ls_loop:
    cmp     %rdi, %rdx
    jge     .Ls_loop_done
    
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   (%rcx, %rdx, 8), %xmm1
    movsd   %xmm1, (%rcx, %rdx, 8)
    
    add     $1, %rdx
    jmp     .Ls_loop
    
.Ls_loop_done:
    add     $1, %r11
    jmp     .Lrow_loop
    
.Ldone:
    ret
