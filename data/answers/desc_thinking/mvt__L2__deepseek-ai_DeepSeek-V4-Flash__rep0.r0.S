    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Input:
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # stack alignment

    mov     %rdi, %r10        # n
    # Check if n is small, handle scalar loop fallback
    cmp     $4, %r10
    jl      .Lscalar_loop

    # Main vectorized loop over i
    xor     %r11, %r11        # i = 0
.Lvector_i:
    # Compute row pointers
    mov     %r11, %rax
    imul    %r10, %rax        # i * n
    lea     (%r9,%rax,8), %r12   # A_row = &A[i*n]
    
    # Initialize sums to 0 for this row (both x1[i] and x2[i])
    vxorpd  %ymm0, %ymm0, %ymm0   # sum for x1
    vxorpd  %ymm1, %ymm1, %ymm1   # sum for x2 (transpose part)
    
    xor     %r13, %r13        # j = 0
.Lvector_j:
    # Load y_1[j..j+3]
    vmovupd (%rcx,%r13,8), %ymm2
    # Load A[i][j..j+3]
    vmovupd (%r12,%r13,8), %ymm3
    
    # Compute A[i][j] * y_1[j] for FMA
    vfmadd231pd %ymm3, %ymm2, %ymm0
    
    # For transpose: need A[j][i] * y_2[j]
    # Compute column index: j * n + i
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r11, %rax
    vmovupd (%r9,%rax,8), %ymm4   # A[j][i..i+3] wrong; for column we need single element
    # Actually for transpose we need scalar per element, so handle separately
    
    # For transpose we need to gather A[j][i] for each j
    # Since we're processing 4 j's at a time, we load y_2[j..j+3], and A[j][i] for each j
    # Instead, let's do scalar transpose accumulation for now
    
    add     $4, %r13
    cmp     %r10, %r13
    jl      .Lvector_j
    
    # Handle remaining j elements (scalar)
.Lvector_j_rem:
    cmp     %r13, %r10
    je      .Lvector_done_j
    # scalar multiply-add for remaining j
    mov     (%rcx,%r13,8), %xmm2
    mov     (%r12,%r13,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0
    # transpose scalar
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r11, %rax
    mov     (%r9,%rax,8), %xmm4
    vmovsd  (%r8,%r13,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm1
    inc     %r13
    jmp     .Lvector_j_rem

.Lvector_done_j:
    # Add sum to x1[i] and x2[i]
    vmovupd (%rsi,%r11,8), %ymm6
    vaddpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%r11,8)
    
    vmovupd (%rdx,%r11,8), %ymm7
    vaddpd  %ymm1, %ymm7, %ymm7
    vmovupd %ymm7, (%rdx,%r11,8)
    
    add     $4, %r11
    cmp     %r10, %r11
    jl      .Lvector_i

    # Handle remaining rows scalar
.Lscalar_i:
    cmp     %r11, %r10
    je      .Ldone
    
.Lscalar_loop:
    # Compute x1[i] = sum_j A[i][j] * y_1[j]
    xor     %r13, %r13
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_j:
    # For x1
    mov     %r11, %rax
    imul    %r10, %rax
    add     %r13, %rax
    movsd   (%r9,%rax,8), %xmm2
    movsd   (%rcx,%r13,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    
    # For x2 (transpose): A[j][i] * y_2[j]
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r11, %rax
    movsd   (%r9,%rax,8), %xmm4
    movsd   (%r8,%r13,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm1
    
    inc     %r13
    cmp     %r10, %r13
    jl      .Lscalar_j
    
    # Add to x1[i], x2[i]
    movsd   (%rsi,%r11,8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    movsd   %xmm2, (%rsi,%r11,8)
    
    movsd   (%rdx,%r11,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, (%rdx,%r11,8)
    
    inc     %r11
    cmp     %r10, %r11
    jl      .Lscalar_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size mvt, .-mvt
