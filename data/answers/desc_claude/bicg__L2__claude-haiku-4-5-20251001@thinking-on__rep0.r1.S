.globl bicg

bicg:
    # Load 7th argument before any register saves
    movq 8(%rsp), %r10   # r10 = r pointer
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    
    # ============================================================
    # Compute q = A * p
    # ============================================================
    xorq %r11, %r11         # r11 = i
.Lq_outer:
    cmpq %rsi, %r11         # i < n?
    jge .Lq_done
    
    xorpd %xmm0, %xmm0     # scalar accumulator
    
    # Calculate byte offset of row i in A
    movq %r11, %rax
    imulq %rdi, %rax        # rax = i * m
    imulq $8, %rax          # rax *= 8 (convert to bytes)
    movq %rdx, %r12
    addq %rax, %r12         # r12 = &A[i*m] in bytes
    
    # Process m elements with vectorization
    xorq %r13, %r13         # r13 = j
.Lq_inner_check:
    leaq 4(%r13), %rax      # rax = j + 4
    cmpq %rdi, %rax         # j + 4 <= m?
    jle .Lq_inner_vec
    
    # Process scalar remainder
    cmpq %rdi, %r13         # j < m?
    jge .Lq_inner_done
    
    movsd (%r12, %r13, 8), %xmm1  # A[i*m + j]
    mulsd (%r9, %r13, 8), %xmm1   # *= p[j]
    addsd %xmm1, %xmm0            # accumulate
    
    incq %r13
    jmp .Lq_inner_check
    
.Lq_inner_vec:
    # Process 4 doubles with AVX
    vxorpd %ymm1, %ymm1, %ymm1
    
    vmovupd (%r12, %r13, 8), %ymm2  # Load A[i*m+j..i*m+j+3]
    vmovupd (%r9, %r13, 8), %ymm3   # Load p[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2      # Element-wise multiply
    vaddpd %ymm2, %ymm1, %ymm1      # Accumulate
    
    # Horizontal reduction: sum all 4 elements of ymm1
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [c, d]
    vaddpd %xmm2, %xmm1, %xmm1      # xmm1 = [a+c, b+d]
    vpermilpd $1, %xmm1, %xmm2      # xmm2 = [b+d, a+c]
    vaddsd %xmm2, %xmm1, %xmm1      # xmm1[0] = (a+c) + (b+d)
    
    addsd %xmm1, %xmm0             # Add to scalar accumulator
    
    addq $4, %r13
    jmp .Lq_inner_check
    
.Lq_inner_done:
    movsd %xmm0, (%r8, %r11, 8)
    incq %r11
    jmp .Lq_outer
    
.Lq_done:
    
    # ============================================================
    # Compute s = A^T * r
    # ============================================================
    xorq %r11, %r11         # r11 = j
.Ls_outer:
    cmpq %rdi, %r11         # j < m?
    jge .Ls_done
    
    xorpd %xmm0, %xmm0     # scalar accumulator
    
    xorq %r12, %r12         # r12 = i
.Ls_inner:
    cmpq %rsi, %r12         # i < n?
    jge .Ls_inner_done
    
    # Calculate index i*m + j
    movq %r12, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    movsd (%rdx, %rax, 8), %xmm1  # A[i*m + j]
    mulsd (%r10, %r12, 8), %xmm1  # *= r[i]
    addsd %xmm1, %xmm0            # accumulate
    
    incq %r12
    jmp .Ls_inner
    
.Ls_inner_done:
    movsd %xmm0, (%rcx, %r11, 8)
    incq %r11
    jmp .Ls_outer
    
.Ls_done:
    
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
