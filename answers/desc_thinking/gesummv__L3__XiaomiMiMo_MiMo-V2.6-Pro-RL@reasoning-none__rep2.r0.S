    .text
    .globl gesummv
gesummv:
    # Arguments:
    #   rdi: n (long)
    #   xmm0: alpha (double)
    #   xmm1: beta (double)
    #   rsi: A (const double*)
    #   rdx: B (const double*)
    #   rcx: tmp (double*)
    #   r8: x (const double*)
    #   r9: y (double*)

    # Check for n <= 0 (though spec says n >= 1, it's good practice)
    test rdi, rdi
    jle .Lret

    # Save callee-saved registers if needed (none used in this simple version)
    # We will modify: rdi (n counter), rsi, rdx, rcx, r8, r9.
    # We will use xmm2, xmm3, xmm4, xmm5.

    mov rcx2, rcx       # Save tmp pointer in a non-argument register? 
                        # Wait, System V uses rcx for 4th arg (tmp).
                        # We can overwrite arguments now as they are in registers.

    # We need to keep n (rdi) available or iterate safely.
    # Let's compute the byte offset for the end of the vector/arrays.
    # end_offset = n * 8
    
    # Save n to a temporary register to use for indexing later
    mov r10, rdi        # r10 = n
    
    # Calculate max offset
    lea r11, [rdi * 8]  # r11 = n*8 (total bytes for vector)
    
    # --- Loop 1: Compute tmp[i] = alpha * (A[i] * x[i]) ---
    
    # Params A in rsi, x in r8, dest tmp in rcx
    
    # Check if we can use AVX2 (256-bit)? 
    # The prompt allows AVX2. Let's use AVX2 for speed.
    
    # Broadcast alpha to ymm register
    vbroadcastsd ymm15, xmm0   # ymm15 = [alpha, alpha, alpha, alpha]
    
    mov rax, 0          # rax = offset*i (0..n*8)
.Lloop1:
    cmp rax, r11
    jge .Lend1
    
    # Check if 32 bytes available (4 doubles)
    lea rbx, [rax + 32]
    cmp rbx, r11
    jg .Ltail1
    
    # AVX2 path
    vmovupd ymm4, [rsi + rax]   # ymm4 = A[i..i+3]
    vmulpd  ymm4, ymm4, [r8 + rax] # ymm4 *= x[i..i+3]
    vmulpd  ymm4, ymm4, ymm15   # ymm4 *= alpha
    vmovupd [rcx + rax], ymm4   # tmp[i..i+3] = ymm4
    
    add rax, 32
    jmp .Lloop1

.Ltail1:
    cmp rax, r11
    jge .Lend1
    # Scalar SSE/Double fallback
    movsd xmm2, [rsi + rax]
    movsd xmm3, [r8 + rax]
    mulsd xmm2, xmm3
    mulsd xmm2, xmm0
    movsd [rcx + rax], xmm2
    
    add rax, 8
    jmp .Lloop1

.Lend1:

    # --- Loop 2: Compute y[i] = beta * (B[i] * x[i]) + tmp[i] ---
    
    # Params B in rdx, x in r8, dest y in r9, tmp in rcx
    
    # Broadcast beta
    vbroadcastsd ymm14, xmm1   # ymm14 = [beta, beta, beta, beta]
    
    mov rax, 0
.Lloop2:
    cmp rax, r11
    jge .Lret
    
    # Check if 32 bytes available
    lea rbx, [rax + 32]
    cmp rbx, r11
    jg .Ltail2
    
    # AVX2 path
    vmovupd ymm4, [rdx + rax]   # ymm4 = B[i..i+3]
    vmulpd  ymm4, ymm4, [r8 + rax] # ymm4 *= x[i..i+3]
    vmulpd  ymm4, ymm4, ymm14   # ymm4 *= beta
    
    vaddpd  ymm4, ymm4, [rcx + rax] # ymm4 += tmp[i..i+3]
    
    vmovupd [r9 + rax], ymm4   # y[i..i+3] = ymm4
    
    add rax, 32
    jmp .Lloop2

.Ltail2:
    cmp rax, r11
    jge .Lret
    
    # Scalar fallback
    movsd xmm2, [rdx + rax]
    movsd xmm3, [r8 + rax]
    mulsd xmm2, xmm3
    mulsd xmm2, xmm1
    
    addsd xmm2, [rcx + rax]
    movsd [r9 + rax], xmm2
    
    add rax, 8
    jmp .Lloop2

.Lret:
    # Restore stack/reg state if changed (we didn't push anything specific)
    # Clear upper bits of YMM registers to avoid penalty
    vzeroupper
    ret
