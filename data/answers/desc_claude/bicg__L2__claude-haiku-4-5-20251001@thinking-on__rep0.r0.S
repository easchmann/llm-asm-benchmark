.globl bicg

bicg:
    # Load 7th argument before any register saves
    mov r10, [rsp + 8]   # r10 = r pointer
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    
    # ============================================================
    # Compute q = A * p
    # ============================================================
    xor r11, r11         # r11 = i
.Lq_outer:
    cmp r11, rsi         # i < n?
    jge .Lq_done
    
    xorpd xmm0, xmm0    # scalar accumulator
    
    # Calculate byte offset of row i in A
    mov rax, r11
    imul rax, rdi        # rax = i * m
    imul rax, 8          # rax *= 8 (convert to bytes)
    lea r12, [rdx + rax] # r12 = &A[i*m]
    
    # Process m elements with vectorization
    xor r13, r13         # r13 = j
.Lq_inner_check:
    lea rax, [r13 + 4]   # rax = j + 4
    cmp rax, rdi         # j + 4 <= m?
    jle .Lq_inner_vec
    
    # Process scalar remainder
    cmp r13, rdi         # j < m?
    jge .Lq_inner_done
    
    movsd xmm1, [r12 + r13*8]  # A[i*m + j]
    mulsd xmm1, [r9 + r13*8]   # *= p[j]
    addsd xmm0, xmm1           # accumulate
    
    inc r13
    jmp .Lq_inner_check
    
.Lq_inner_vec:
    # Process 4 doubles with AVX
    vxorpd ymm1, ymm1, ymm1
    
    vmovupd ymm2, [r12 + r13*8]  # Load A[i*m+j..i*m+j+3]
    vmovupd ymm3, [r9 + r13*8]   # Load p[j..j+3]
    vmulpd ymm2, ymm2, ymm3      # Element-wise multiply
    vaddpd ymm1, ymm1, ymm2      # Accumulate
    
    # Horizontal reduction: sum all 4 elements of ymm1
    vextractf128 xmm2, ymm1, 1   # xmm2 = [c, d]
    vaddpd xmm1, xmm1, xmm2      # xmm1 = [a+c, b+d]
    vpermilpd xmm2, xmm1, 1      # xmm2 = [b+d, a+c]
    vaddsd xmm2, xmm1, xmm2      # xmm2 = [sum, ...]
    
    addsd xmm0, xmm2             # Add to scalar accumulator
    
    add r13, 4
    jmp .Lq_inner_check
    
.Lq_inner_done:
    movsd [r8 + r11*8], xmm0
    inc r11
    jmp .Lq_outer
    
.Lq_done:
    
    # ============================================================
    # Compute s = A^T * r
    # ============================================================
    xor r11, r11         # r11 = j
.Ls_outer:
    cmp r11, rdi         # j < m?
    jge .Ls_done
    
    xorpd xmm0, xmm0    # scalar accumulator
    
    xor r12, r12         # r12 = i
.Ls_inner:
    cmp r12, rsi         # i < n?
    jge .Ls_inner_done
    
    # Calculate index i*m + j
    mov rax, r12
    imul rax, rdi
    add rax, r11
    
    movsd xmm1, [rdx + rax*8]  # A[i*m + j]
    mulsd xmm1, [r10 + r12*8]  # *= r[i]
    addsd xmm0, xmm1           # accumulate
    
    inc r12
    jmp .Ls_inner
    
.Ls_inner_done:
    movsd [rcx + r11*8], xmm0
    inc r11
    jmp .Ls_outer
    
.Ls_done:
    
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
