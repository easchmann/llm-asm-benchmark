    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Argument registers (System V AMD64):
    # rdi = ni (long)
    # rsi = nj (long)
    # rdx = nk (long)
    # rcx = nl (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # r8  = tmp (double*)
    # r9  = A (const double*)
    # [rsp+8]  = B (const double*)
    # [rsp+16] = C (const double*)
    # [rsp+24] = D (double*)
    
    # Save callee-saved registers and set up stack frame
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32  # extra stack space, align to 32 bytes

    # Load args from stack
    # After push rbp and 5 more pushes (6 pushes = 48 bytes), then sub rsp, 32
    # So rsp points to 32 bytes below the original rsp.
    # Original rsp had:
    #   +0: return address
    #   +8: B
    #   +16: C
    #   +24: D
    # After 6 pushes: rsp = original_rsp - 48
    # After sub rsp, 32: rsp = original_rsp - 80
    # So B is at rsp + 8 + 48 + 32 = rsp + 88
    # Wait, let me recalculate.
    
    # At function entry: rsp points to return address, rsp+8 to first stack arg (B)
    # After push rbp: rsp -= 8, rbp saved at new rsp
    # After push rbx: rsp -= 8
    # After push r12: rsp -= 8
    # After push r13: rsp -= 8
    # After push r14: rsp -= 8
    # After push r15: rsp -= 8
    # So 6 pushes total: rsp = original_rsp - 48
    # Then sub rsp, 32: rsp = original_rsp - 80
    # 
    # B was at original_rsp + 8, so relative to current rsp: (original_rsp + 8) - (original_rsp - 80) = 88
    # C was at original_rsp + 16, so: 16 + 80 = 96
    # D was at original_rsp + 24, so: 24 + 80 = 104
    
    mov r12, [rsp + 88]   # B
    mov r13, [rsp + 96]   # C
    mov r14, [rsp + 104]  # D

    # Save alpha and beta to memory for later use
    movq [rsp], xmm0       # alpha
    movq [rsp + 8], xmm1   # beta

    # Set up loop variables
    # ni = rdi
    # nj = rsi
    # nk = rdx
    # nl = rcx
    
    # tmp pointer = r8
    # A pointer = r9

    # We'll compute tmp = alpha * A * B first
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    
    # For each i from 0 to ni-1
    xor r10, r10  # i = 0
.Louter_i:
    cmp r10, rdi
    jae .Ldone_outer_i
    
    # For each j from 0 to nj-1
    xor r11, r11  # j = 0
    
    .Louter_j:
        cmp r11, rsi
        jae .Lnext_i
        
        # Compute sum_k A[i][k] * B[k][j]
        # A[i][k] = A + i*nk + k (in double units, so multiply by 8 for byte offset)
        # B[k][j] = B + k*nj + j
        
        # Load alpha
        movsd xmm0, [rsp]
        
        # Initialize accumulator
        xorps xmm1, xmm1  # sum = 0
        
        xor r15, r15     # k = 0
        .Linner_k:
            cmp r15, rdx
            jae .Lend_k
            
            # A[i][k] = A + (i*nk + k) * 8
            # Use lea to compute offset, but we need to multiply by 8 for doubles
            # Let's use 64-bit arithmetic
            mov rbx, r10
            imul rbx, rdx
            add rbx, r15
            mov rbx, [r9 + rbx*8]
            movq xmm2, rbx
            
            # B[k][j] = B + (k*nj + j) * 8
            mov rbx, r15
            imul rbx, rsi
            add rbx, r11
            mov rbx, [r12 + rbx*8]
            movq xmm3, rbx
            
            # Convert to double
            cvtq2sd xmm2, xmm2
            cvtq2sd xmm3, xmm3
            
            # Multiply and add to sum
            mulsd xmm2, xmm3
            addsd xmm1, xmm2
            
            inc r15
            jmp .Linner_k
        .Lend_k:
        
        # Multiply sum by alpha
        mulsd xmm1, xmm0
        
        # Store to tmp[i][j]
        # tmp[i][j] = tmp + (i*nj + j) * 8
        mov rbx, r10
        imul rbx, rsi
        add rbx, r11
        movq [r8 + rbx*8], xmm1
        
        inc r11
        jmp .Louter_j
    .Lnext_i:
        inc r10
        jmp .Louter_i
    .Ldone_outer_i:
    
    # Now compute D = beta * D + tmp * C
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    
    # For each i from 0 to ni-1
    xor r10, r10  # i = 0
    .Louter_i2:
        cmp r10, rdi
        jae .Ldone_outer_i2
        
        # For each j from 0 to nl-1
        xor r11, r11  # j = 0
        .Louter_j2:
            cmp r11, rcx
            jae .Lnext_i2
            
            # Load beta
            movsd xmm0, [rsp + 8]
            
            # Load current D[i][j]
            # D[i][j] = D + (i*nl + j) * 8
            mov rbx, r10
            imul rbx, rcx
            add rbx, r11
            movsd xmm1, [r14 + rbx*8]
            
            # Multiply by beta
            mulsd xmm1, xmm0
            
            # Compute sum_k tmp[i][k] * C[k][j]
            xorps xmm2, xmm2  # sum = 0
            xor r15, r15     # k = 0
            .Linner_k2:
                cmp r15, rsi
                jae .Lend_k2
                
                # tmp[i][k] = tmp + (i*nj + k) * 8
                mov rbx, r10
                imul rbx, rsi
                add rbx, r15
                movsd xmm3, [r8 + rbx*8]
                
                # C[k][j] = C + (k*nl + j) * 8
                mov rbx, r15
                imul rbx, rcx
                add rbx, r11
                movsd xmm4, [r13 + rbx*8]
                
                mulsd xmm3, xmm4
                addsd xmm2, xmm3
                
                inc r15
                jmp .Linner_k2
            .Lend_k2:
            
            # Add sum to beta*D[i][j]
            addsd xmm1, xmm2
            
            # Store back to D[i][j]
            mov rbx, r10
            imul rbx, rcx
            add rbx, r11
            movsd [r14 + rbx*8], xmm1
            
            inc r11
            jmp .Louter_j2
        .Lnext_i2:
            inc r10
            jmp .Louter_i2
    .Ldone_outer_i2:
    
    # Epilogue
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size mm2, .-mm2
