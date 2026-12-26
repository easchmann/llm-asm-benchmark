.globl cholesky
cholesky:
    # rdi = n, rsi = A
    # Returns 0 on success, k+1 if not positive definite at column k
    
    push    %r12
    push    %r13
    
    mov     %rdi, %r8       # r8 = n
    xor     %r9, %r9        # r9 = j (current column)
    
    cmp     $0, %r8
    jle     .L_success
    
.L_j_loop:
    cmp     %r8, %r9
    jge     .L_success
    
    # Process column j: A[i,j] for i from j to n-1
    mov     %r9, %r10       # r10 = i
    
.L_i_loop:
    cmp     %r8, %r10
    jge     .L_i_done
    
    # Calculate address of A[i,j]
    mov     %r10, %rax
    imul    %r8, %rax       # rax = i*n
    add     %r9, %rax       # rax = i*n + j
    lea     (%rsi, %rax, 8), %r11
    movsd   (%r11), %xmm2   # Load A[i,j]
    
    # Subtract sum of A[i,k]*A[j,k] for k=0..j-1
    xor     %r12, %r12      # r12 = k
    
.L_k_loop:
    cmp     %r9, %r12
    jge     .L_k_done
    
    # Load A[i,k]
    mov     %r10, %rax
    imul    %r8, %rax
    add     %r12, %rax
    lea     (%rsi, %rax, 8), %r13
    movsd   (%r13), %xmm0
    
    # Load A[j,k]
    mov     %r9, %rax
    imul    %r8, %rax
    add     %r12, %rax
    lea     (%rsi, %rax, 8), %rcx
    movsd   (%rcx), %xmm1
    
    # A[i,j] -= A[i,k] * A[j,k]
    mulsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm2
    
    add     $1, %r12
    jmp     .L_k_loop
    
.L_k_done:
    # Store updated A[i,j]
    movsd   %xmm2, (%r11)
    
    add     $1, %r10
    jmp     .L_i_loop
    
.L_i_done:
    # Compute A[j,j] = sqrt(A[j,j])
    mov     %r9, %rax
    imul    %r8, %rax
    add     %r9, %rax
    lea     (%rsi, %rax, 8), %r10
    movsd   (%r10), %xmm0
    
    # Check if A[j,j] > 0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .L_fail
    
    # Take square root and store
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r10)
    
    # Scale: A[i,j] /= A[j,j] for i from j+1 to n-1
    mov     %r9, %r11
    add     $1, %r11
    
.L_scale_loop:
    cmp     %r8, %r11
    jge     .L_scale_done
    
    mov     %r11, %rax
    imul    %r8, %rax
    add     %r9, %rax
    lea     (%rsi, %rax, 8), %rcx
    movsd   (%rcx), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    
    add     $1, %r11
    jmp     .L_scale_loop
    
.L_scale_done:
    # Advance to next column
    add     $1, %r9
    jmp     .L_j_loop
    
.L_success:
    xor     %rax, %rax
    pop     %r13
    pop     %r12
    ret
    
.L_fail:
    # Return j+1 where j is the column that failed
    mov     %r9, %rax
    add     $1, %rax
    pop     %r13
    pop     %r12
    ret
