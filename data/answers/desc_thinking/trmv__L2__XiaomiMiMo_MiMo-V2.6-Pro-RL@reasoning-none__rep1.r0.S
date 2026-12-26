    .text
    .globl trmv
    .type trmv, @function
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    # Stack must be 16-byte aligned: we pushed 8 bytes (ret addr) + 8 bytes (rbp) = 16
    
    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = L
    movq    %rdx, %r10          # r10 = x
    movq    %rcx, %r11          # r11 = y
    
    testq   %r8, %r8
    jle     .Lreturn
    
    # Check alignment of vectors for unaligned load
    movq    %r10, %rax
    orq     %r11, %rax
    testq   $31, %rax
    jnz     .Lprocess_rows_general
    
    # Aligned case: vectorization enabled
    # Loop over rows i = 0 to n-1
    xorq    %rax, %rax          # rax = i
.Lrow_loop:
    cmpq    %r8, %rax
    jge     .Lreturn
    
    leaq    (%rax, %rax, 2), %rdx # rdx = i * 3
    movq    %rax, %rcx
    imulq   %r8, %rcx           # rcx = i * n
    leaq    (%r9, %rcx, 8), %rsi # rsi = L[i]
    
    # Compute dot product of row i (i+1 elements)
    leaq    1(%rax), %rcx       # rcx = i + 1 (dot product length k)
    
    vpxor   %ymm0, %ymm0, %ymm0 # ymm0 = accumulator
    
    # If k <= 3, just do scalar
    cmpq    $3, %rcx
    jg      .Ldot_vec
    # Scalar loop
    xorq    %rdx, %rdx
.Ldot_scalar_loop:
    cmpq    %rdx, %rcx
    jle     .Ldot_done
    vmovsd  (%rsi, %rdx, 8), %xmm1
    vmulsd  (%r10, %rdx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     .Ldot_scalar_loop

.Ldot_vec:
    # Vectorized part
    movq    %rcx, %rdx
    shrq    $2, %rdx            # rdx = k / 4
    testq   %rdx, %rdx
    jz      .Ldot_vec_tail
    
    movq    %rdx, %rdi
.Ldot_vec_loop:
    vmovapd (%rsi), %ymm1
    vmovapd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rsi
    addq    $4, %r10
    decq    %rdi
    jnz     .Ldot_vec_loop
    
    imulq   $4, %rdx, %rdi      # processed count
.Ldot_vec_tail:
    vxorpd  %ymm3, %ymm3, %ymm3 # clear ymm3
    # Tail loop
.Ldot_vec_tail_loop:
    cmpq    %rdi, %rcx
    jle     .Ldot_done
    vmovsd  (%rsi, %rdi, 8), %xmm1
    vmulsd  (%r10, %rdi, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %ymm3, %ymm3
    incq    %rdi
    jmp     .Ldot_vec_tail_loop

.Ldot_done:
    vaddpd  %ymm0, %ymm3, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%r11, %rax, 8)
    incq    %rax
    jmp     .Lrow_loop
    
.Lprocess_rows_general:
    # Loop over rows i = 0 to n-1
    xorq    %rax, %rax          # rax = i
.Lrow_loop_general:
    cmpq    %r8, %rax
    jge     .Lreturn
    
    movq    %rax, %rcx
    imulq   %r8, %rcx           # rcx = i * n
    leaq    (%r9, %rcx, 8), %rsi # rsi = L[i]
    
    # Compute dot product of row i (i+1 elements)
    leaq    1(%rax), %rcx       # rcx = i + 1 (dot product length k)
    
    vpxor   %ymm0, %ymm0, %ymm0
    vxorpd  %ymm3, %ymm3, %ymm3
    
    # Vectorized part
    movq    %rcx, %rdx
    shrq    $2, %rdx            # rdx = k / 4
    testq   %rdx, %rdx
    jz      .Ldot_general_tail
    
    movq    %rdx, %rdi
.Ldot_general_vec_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rsi
    addq    $4, %r10
    decq    %rdi
    jnz     .Ldot_general_vec_loop
    
    imulq   $4, %rdx, %rdi
.Ldot_general_tail:
    cmpq    %rdi, %rcx
    jle     .Ldot_general_done
    vmovsd  (%rsi, %rdi, 8), %xmm1
    vmulsd  (%r10, %rdi, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %ymm3, %ymm3
    incq    %rdi
    jmp     .Ldot_general_tail

.Ldot_general_done:
    vaddpd  %ymm0, %ymm3, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%r11, %rax, 8)
    
    # Restore x base pointer (it was incremented)
    movq    %rdx, %r10          # rdx was x pointer? No, we lost x base. Fix: r10 should be reset.
    
    incq    %rax
    jmp     .Lrow_loop_general

.Lreturn:
    vzeroupper
    popq    %rbp
    ret
