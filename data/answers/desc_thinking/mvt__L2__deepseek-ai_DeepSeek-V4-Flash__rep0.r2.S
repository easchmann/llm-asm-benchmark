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

    mov     %rdi, %r10        # n

    # If n < 4, go scalar
    cmp     $4, %r10
    jl      .Lscalar_all

    # Main vectorized loop over i (outer)
    xor     %r11, %r11        # i = 0
.Lvector_i:
    # Compute row pointer for A[i][0]
    mov     %r11, %rax
    imul    %r10, %rax        # i*n
    lea     (%r9,%rax,8), %r12   # A_row = &A[i*n]

    # Initialize sums for this row
    vxorpd  %ymm0, %ymm0, %ymm0   # sum for x1
    vxorpd  %ymm1, %ymm1, %ymm1   # sum for x2 (transpose)

    xor     %r13, %r13        # j = 0
    
    # Process 4 elements at a time
.Lvector_j:
    # Check if we have at least 4 more elements
    mov     %r10, %rax
    sub     %r13, %rax        # remaining = n - j
    cmp     $4, %rax
    jl      .Lvector_j_rem

    # Load y_1[j..j+3] and A[i][j..j+3]
    vmovupd (%rcx,%r13,8), %ymm2      # y_1[j..j+3]
    vmovupd (%r12,%r13,8), %ymm3      # A[i][j..j+3]

    # FMA for x1: sum += A[i][j] * y_1[j]
    vfmadd231pd %ymm3, %ymm2, %ymm0

    # For transpose, we need A[j][i] for each j, A[j+1][i], etc.
    # Load y_2[j..j+3]
    vmovupd (%r8,%r13,8), %ymm4       # y_2[j..j+3]

    # Build vector of A[j][i], A[j+1][i], A[j+2][i], A[j+3][i]
    # We need to gather these - use scalar loads and inserts
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r11, %rax                # j*n + i
    vmovsd  (%r9,%rax,8), %xmm5       # A[j][i]
    
    lea     (%r13), %rax
    inc     %rax
    imul    %r10, %rax
    add     %r11, %rax
    vmovsd  (%r9,%rax,8), %xmm6       # A[j+1][i]
    vunpcklpd %xmm6, %xmm5, %xmm5     # xmm5 = [A[j][i], A[j+1][i]]
    
    lea     (%r13), %rax
    add     $2, %rax
    imul    %r10, %rax
    add     %r11, %rax
    vmovsd  (%r9,%rax,8), %xmm6       # A[j+2][i]
    
    lea     (%r13), %rax
    add     $3, %rax
    imul    %r10, %rax
    add     %r11, %rax
    vmovsd  (%r9,%rax,8), %xmm7       # A[j+3][i]
    vunpcklpd %xmm7, %xmm6, %xmm6     # xmm6 = [A[j+2][i], A[j+3][i]]
    
    vinsertf128 $1, %xmm6, %ymm5, %ymm5  # ymm5 = [A[j][i], A[j+1][i], A[j+2][i], A[j+3][i]]

    # FMA for x2: sum2 += A[j][i] * y_2[j]
    vfmadd231pd %ymm5, %ymm4, %ymm1

    add     $4, %r13
    jmp     .Lvector_j

.Lvector_j_rem:
    # Handle remaining elements scalar
.Lvector_j_rem_loop:
    cmp     %r13, %r10
    jle     .Lvector_done_j

    # Scalar accumulation for x1
    mov     %r11, %rax
    imul    %r10, %rax
    add     %r13, %rax
    movsd   (%r9,%rax,8), %xmm2       # A[i][j]
    movsd   (%rcx,%r13,8), %xmm3      # y_1[j]
    vfmadd231sd %xmm2, %xmm3, %xmm0

    # Scalar accumulation for x2 (transpose)
    mov     %r13, %rax
    imul    %r10, %rax
    add     %r11, %rax
    movsd   (%r9,%rax,8), %xmm2       # A[j][i]
    movsd   (%r8,%r13,8), %xmm3       # y_2[j]
    vfmadd231sd %xmm2, %xmm3, %xmm1

    inc     %r13
    jmp     .Lvector_j_rem_loop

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
    jmp     .Ldone

# Scalar fallback for n < 4
.Lscalar_all:
    xor     %r11, %r11        # i = 0
.Lscalar_i:
    cmp     %r11, %r10
    jge     .Ldone

    # Compute x1[i] and x2[i] scalar
    xor     %r13, %r13
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_j:
    # x1 accumulate: A[i][j] * y_1[j]
    mov     %r11, %rax
    imul    %r10, %rax
    add     %r13, %rax
    movsd   (%r9,%rax,8), %xmm2
    movsd   (%rcx,%r13,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0

    # x2 accumulate: A[j][i] * y_2[j]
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
    jmp     .Lscalar_i

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size mvt, .-mvt
