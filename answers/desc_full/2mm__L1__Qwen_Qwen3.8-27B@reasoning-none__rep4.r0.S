    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Argument registers:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = alpha (as double in xmm0? No, System V: doubles are in xmm registers)
    # 
    # Wait, let me reconsider. System V AMD64 ABI:
    # Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
    # Floating point args: xmm0, xmm1, xmm2, ...
    # 
    # Function signature:
    # void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    # 
    # Args:
    # 1. ni -> rdi
    # 2. nj -> rsi
    # 3. nk -> rdx
    # 4. nl -> rcx
    # 5. alpha -> xmm0
    # 6. beta -> xmm1
    # 7. tmp -> r8
    # 8. A -> r9
    # 9. B -> stack (rsp + 8)
    # 10. C -> stack (rsp + 16)
    # 11. D -> stack (rsp + 24)
    
    # Save callee-saved registers and set up stack frame
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32  # extra stack space, align to 32 bytes
    
    # Load args from stack
    mov r12, [rsp + 40]   # B
    mov r13, [rsp + 48]   # C
    mov r14, [rsp + 56]   # D
    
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
    mov r15, rdi  # ni for A row stride
    mov r13b, rdx  # nk
    # A row i starts at r9 + i*nk*8 bytes
    # B column j: B[k][j] is at r12 + k*nj*8 + j*8
    
    .Louter_j:
        cmp r11, rsi
        jae .Lnext_i
        
        # Compute sum_k A[i][k] * B[k][j]
        # A[i][k] = *(r9 + i*nk + k)
        # B[k][j] = *(r12 + k*nj + j)
        
        # Load alpha
        movsd xmm0, [rsp]
        
        # Initialize accumulator
        xorps xmm1, xmm1  # sum = 0
        
        xor r12r, r12r   # k = 0 (using r12r as a temp? No, r12 is B pointer)
        # Let me use different registers
        # r12 = B, r13 = C, r14 = D, r8 = tmp, r9 = A
        # Need to use some other register for k
        # Let's use rbp (already saved) or a new one
        # Actually, rbp is saved, we can use it
        # But let me use a different approach with r15 as scratch
        
        # Recompute:
        # r15 will be used for k loop
        xor r15, r15     # k = 0
        .Linner_k:
            cmp r15, rdx
            jae .Lend_k
            
            # A[i][k] = A + i*nk + k
            # Address = r9 + r10*rdx + r15
            # (in double indices)
            lea r14r, [r9 + r10*rdx + r15]
            movsd xmm2, [r14r]
            
            # B[k][j] = B + k*nj + j
            # Address = r12 + r15*rsi + r11
            lea r14r, [r12 + r15*rsi + r11]
            movsd xmm3, [r14r]
            
            # Multiply and add to sum
            mulsd xmm2, xmm3
            addsd xmm1, xmm2
            
            inc r15
            jmp .Linner_k
        .Lend_k:
        
        # Multiply sum by alpha
        mulsd xmm1, xmm0
        
        # Store to tmp[i][j]
        # tmp[i][j] = tmp + i*nj + j
        lea r14r, [r8 + r10*rsi + r11]
        movsd [r14r], xmm1
        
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
            # D[i][j] = D + i*nl + j
            lea r14r, [r14 + r10*rcx + r11]
            movsd xmm1, [r14r]
            
            # Multiply by beta
            mulsd xmm1, xmm0
            
            # Compute sum_k tmp[i][k] * C[k][j]
            xorps xmm2, xmm2  # sum = 0
            xor r15, r15     # k = 0
            .Linner_k2:
                cmp r15, rsi
                jae .Lend_k2
                
                # tmp[i][k] = tmp + i*nj + k
                lea r14r, [r8 + r10*rsi + r15]
                movsd xmm3, [r14r]
                
                # C[k][j] = C + k*nl + j
                lea r14r, [r13 + r15*rcx + r11]
                movsd xmm4, [r14r]
                
                mulsd xmm3, xmm4
                addsd xmm2, xmm3
                
                inc r15
                jmp .Linner_k2
            .Lend_k2:
            
            # Add sum to beta*D[i][j]
            addsd xmm1, xmm2
            
            # Store back to D[i][j]
            lea r14r, [r14 + r10*rcx + r11]
            movsd [r14r], xmm1
            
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
