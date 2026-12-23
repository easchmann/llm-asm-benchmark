.globl bicg
.text

bicg:
    # Arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
    # r (7th argument) is at [rsp+8]
    
    push %r12
    
    # Get r pointer (7th argument)
    mov 16(%rsp), %r10
    
    # Initialize s to 0 using AVX for speed
    vpxor %ymm0, %ymm0, %ymm0
    xor %r11, %r11
    
.init_loop:
    cmp %rdi, %r11
    jge .init_done
    
    # Check if we can process 4 elements at once
    mov %rdi, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .init_scalar
    
    # Zero out 4 doubles at once with AVX
    vmovupd %ymm0, (%rcx, %r11, 8)
    add $4, %r11
    jmp .init_loop
    
.init_scalar:
    # Zero out remaining scalars
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rcx, %r11, 8)
    inc %r11
    jmp .init_loop
    
.init_done:
    # Main loop over rows
    xor %r11, %r11  # i counter
    
.row_loop:
    cmp %rsi, %r11
    jge .main_done
    
    # Calculate q[i] = sum of A[i][j] * p[j]
    pxor %xmm0, %xmm0
    xor %r12, %r12  # j counter
    
    # Load r[i]
    movsd (%r10, %r11, 8), %xmm1
    
.inner_dot_loop:
    cmp %rdi, %r12
    jge .inner_dot_done
    
    # Calculate A[i*m+j]
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    
    # Load A[i][j] and p[j], multiply, and add to q[i]
    movsd (%rdx, %rax, 8), %xmm2
    movsd (%r9, %r12, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    inc %r12
    jmp .inner_dot_loop
    
.inner_dot_done:
    # Store q[i]
    movsd %xmm0, (%r8, %r11, 8)
    
    # Update s: for each j, s[j] += r[i] * A[i][j]
    xor %r12, %r12
    
.inner_update_loop:
    cmp %rdi, %r12
    jge .inner_update_done
    
    # Calculate A[i*m+j]
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    
    # Load A[i][j], multiply by r[i], load s[j], add, and store
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rcx, %r12, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rcx, %r12, 8)
    
    inc %r12
    jmp .inner_update_loop
    
.inner_update_done:
    inc %r11
    jmp .row_loop
    
.main_done:
    pop %r12
    ret
