.globl gesummv

gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (const double *)
    # rdx = B (const double *)
    # rcx = tmp (double *, unused)
    # r8 = x (const double *)
    # r9 = y (double *)
    
    test rdi, rdi
    jle .Lend
    
    # Broadcast alpha and beta to YMM registers for vector operations
    vbroadcastsd ymm6, xmm0
    vbroadcastsd ymm7, xmm1
    
    xor r10, r10         # i = 0
    
.Li_loop:
    cmp r10, rdi
    jge .Lend
    
    # Initialize accumulators for y[i]
    vxorpd ymm2, ymm2, ymm2      # vector accumulator (4 elements)
    xorpd xmm9, xmm9             # scalar accumulator (remainder)
    
    xor r11, r11         # j = 0
    
.Lj_loop:
    cmp r11, rdi
    jge .Lj_done
    
    # Check how many elements remain
    mov rax, rdi
    sub rax, r11
    
    # Process 4 elements with AVX2 if possible
    cmp rax, 4
    jl .Lj_scalar
    
    # Vector path: process 4 elements
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load 4 elements from each array
    vmovupd ymm3, [rsi + rax*8]  # A[i*n+j..j+3]
    vmovupd ymm4, [r8 + r11*8]   # x[j..j+3]
    vmovupd ymm5, [rdx + rax*8]  # B[i*n+j..j+3]
    
    # Accumulate: alpha * A * x
    vmulpd ymm3, ymm3, ymm4
    vmulpd ymm3, ymm3, ymm6
    vaddpd ymm2, ymm2, ymm3
    
    # Accumulate: beta * B * x
    vmulpd ymm5, ymm5, ymm4
    vmulpd ymm5, ymm5, ymm7
    vaddpd ymm2, ymm2, ymm5
    
    add r11, 4
    jmp .Lj_loop
    
.Lj_scalar:
    # Scalar path: process remaining elements one by one
    cmp r11, rdi
    jge .Lj_done
    
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    movsd xmm3, [rsi + rax*8]
    movsd xmm4, [r8 + r11*8]
    
    mulsd xmm3, xmm4
    mulsd xmm3, xmm0
    addsd xmm9, xmm3
    
    movsd xmm5, [rdx + rax*8]
    mulsd xmm5, xmm4
    mulsd xmm5, xmm1
    addsd xmm9, xmm5
    
    inc r11
    jmp .Lj_scalar
    
.Lj_done:
    # Reduce vector accumulator (4 elements) to single scalar
    vextractf128 xmm3, ymm2, 1   # Extract high 128 bits
    vaddpd xmm2, xmm2, xmm3      # Add high and low 128-bit halves
    vpermilpd xmm3, xmm2, 1      # Swap the two 64-bit elements
    vaddsd xmm2, xmm2, xmm3      # Final sum in low 64 bits
    
    # Add scalar accumulator
    addsd xmm2, xmm9
    
    # Store y[i]
    movsd [r9 + r10*8], xmm2
    
    inc r10
    jmp .Li_loop
    
.Lend:
    vzeroupper
    ret
