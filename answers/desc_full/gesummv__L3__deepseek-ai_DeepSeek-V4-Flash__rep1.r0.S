    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, 
#              const double *B, double *tmp, const double *x, double *y)
# Arguments:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp                   # align stack

    # Save alpha and beta in registers
    vmovsd  %xmm0, %xmm8               # alpha
    vmovsd  %xmm1, %xmm9               # beta
    
    # r12 = n
    movq    %rdi, %r12
    # r13 = A, r14 = B, r15 = tmp, rbx = x, rbp = y
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %rbp
    
    # Broadcast alpha and beta to vector registers
    vbroadcastsd %xmm8, %ymm10        # ymm10 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm9, %ymm11        # ymm11 = [beta, beta, beta, beta]
    
    # For each row i in [0, n)
    xorq    %r10, %r10                # i = 0
row_loop:
    cmpq    %r12, %r10
    jge     done
    
    # Compute tmp[i] = alpha * (A[i][:] . x)
    # We'll compute dot product using vector operations
    vxorpd  %ymm0, %ymm0, %ymm0      # acc = 0
    xorq    %r11, %r11                # j = 0
    
    # Pointer to A[i][0] = A + i*n
    movq    %r13, %rax
    imulq   %r12, %r10, %rcx          # rcx = i*n
    addq    %rcx, %rax                # rax = &A[i][0]
    
col_loop:
    cmpq    %r12, %r11
    jge     end_col
    
    # Process 4 elements at a time
    leaq    4(%r11), %rsi
    cmpq    %rsi, %r12
    jl      scalar_col
    
    # Load 4 elements from A row
    vmovupd (%rax,%r11,8), %ymm1      # A[i][j:j+4]
    # Load 4 elements from x
    vmovupd (%rbx,%r11,8), %ymm2      # x[j:j+4]
    
    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    addq    $4, %r11
    addq    $32, %rax                 # advance by 4 doubles
    jmp     col_loop
    
scalar_col:
    # Handle remaining scalar elements
    cmpq    %r12, %r11
    jge     end_col
    
    movsd   (%rax), %xmm1             # A[i][j]
    movsd   (%rbx,%r11,8), %xmm2      # x[j]
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    addq    $8, %rax
    jmp     scalar_col
    
end_col:
    # Reduce acc (ymm0) to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r10,8)      # tmp[i] = dot
    vmulpd  %ymm10, %ymm0, %ymm0      # scale by alpha (only low scalar used)
    vmovsd  %xmm0, (%r15,%r10,8)      # store alpha * tmp
    
    # Now compute y[i] = beta * (B[i][:] . x) + alpha * tmp[i]
    # Recompute dot product for B
    vxorpd  %ymm0, %ymm0, %ymm0      # acc = 0
    xorq    %r11, %r11                # j = 0
    
    # Pointer to B[i][0] = B + i*n
    movq    %r14, %rax
    imulq   %r12, %r10, %rcx          # rcx = i*n
    addq    %rcx, %rax                # rax = &B[i][0]
    
col_loop_b:
    cmpq    %r12, %r11
    jge     end_col_b
    
    leaq    4(%r11), %rsi
    cmpq    %rsi, %r12
    jl      scalar_col_b
    
    vmovupd (%rax,%r11,8), %ymm1      # B[i][j:j+4]
    vmovupd (%rbx,%r11,8), %ymm2      # x[j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    addq    $4, %r11
    addq    $32, %rax
    jmp     col_loop_b
    
scalar_col_b:
    cmpq    %r12, %r11
    jge     end_col_b
    
    movsd   (%rax), %xmm1             # B[i][j]
    movsd   (%rbx,%r11,8), %xmm2      # x[j]
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    addq    $8, %rax
    jmp     scalar_col_b
    
end_col_b:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0 has beta * dot
    vmulpd  %ymm11, %ymm0, %ymm0      # scale by beta
    # Add alpha * tmp[i]
    vmovsd  (%r15,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r10,8)      # y[i] = result
    
    incq    %r10
    jmp     row_loop

done:
    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gesummv, .-gesummv
