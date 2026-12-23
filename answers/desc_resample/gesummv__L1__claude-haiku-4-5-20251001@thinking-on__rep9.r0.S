.globl gesummv
gesummv:
    # Arguments (System V x86-64):
    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = A (const double*)
    # rcx = B (const double*)
    # r8 = tmp (double*)
    # r9 = x (const double*)
    # [rsp+8] = y (double*)
    
    mov 8(%rsp), %rax           # rax = y
    test %rdi, %rdi
    jle .done
    
    xor %r10, %r10              # r10 = i counter
    
.loop_i:
    cmp %rdi, %r10
    jge .done
    
    vpxor %ymm2, %ymm2, %ymm2   # ymm2 = tmp_sum (4 doubles)
    vpxor %ymm3, %ymm3, %ymm3   # ymm3 = y_sum (4 doubles)
    
    xor %r11, %r11              # r11 = j counter
    
.loop_j:
    # Check if we can process 4 elements
    mov %rdi, %r12
    sub %r11, %r12              # r12 = n - j
    cmp $4, %r12
    jl .scalar_tail
    
    # Compute row index: i*n + j
    mov %r10, %r13
    imul %rdi, %r13
    add %r11, %r13              # r13 = i*n + j
    
    # Load 4 elements: A[i][j:j+4], x[j:j+4], B[i][j:j+4]
    vmovupd (%rdx, %r13, 8), %ymm4  # ymm4 = A[i][j:j+4]
    vmovupd (%r9, %r11, 8), %ymm5   # ymm5 = x[j:j+4]
    vmulpd %ymm5, %ymm4, %ymm4      # ymm4 = A[i][j:j+4] * x[j:j+4]
    vaddpd %ymm4, %ymm2, %ymm2      # Accumulate A products
    
    vmovupd (%rcx, %r13, 8), %ymm4  # ymm4 = B[i][j:j+4]
    vmulpd %ymm5, %ymm4, %ymm4      # ymm4 = B[i][j:j+4] * x[j:j+4]
    vaddpd %ymm4, %ymm3, %ymm3      # Accumulate B products
    
    add $4, %r11
    jmp .loop_j
    
.scalar_tail:
    cmp %rdi, %r11
    jge .end_j
    
    # Process remaining single elements
    mov %r10, %r12
    imul %rdi, %r12
    add %r11, %r12              # r12 = i*n + j
    
    movsd (%rdx, %r12, 8), %xmm4   # A[i][j]
    movsd (%r9, %r11, 8), %xmm5    # x[j]
    mulsd %xmm5, %xmm4             # A[i][j] * x[j]
    addsd %xmm4, %xmm2
    
    movsd (%rcx, %r12, 8), %xmm4   # B[i][j]
    mulsd %xmm5, %xmm4             # B[i][j] * x[j]
    addsd %xmm4, %xmm3
    
    inc %r11
    jmp .scalar_tail
    
.end_j:
    # Reduce ymm2 to scalar: sum all 4 doubles
    vpermilpd $0b01, %ymm2, %ymm4  # Swap within 128-bit lanes
    vaddpd %ymm4, %ymm2, %ymm2     # Pairwise sums
    vextracti128 $1, %ymm2, %xmm4  # Extract upper 128 bits
    addsd %xmm4, %xmm2             # Final sum in xmm2[0:63]
    
    # Reduce ymm3 to scalar: sum all 4 doubles
    vpermilpd $0b01, %ymm3, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vextracti128 $1, %ymm3, %xmm4
    addsd %xmm4, %xmm3
    
    # tmp[i] = xmm2
    movsd %xmm2, (%r8, %r10, 8)
    
    # y[i] = alpha * tmp[i] + beta * y[i]
    mulsd %xmm0, %xmm2             # alpha * tmp[i]
    mulsd %xmm1, %xmm3             # beta * y_sum
    addsd %xmm3, %xmm2             # sum
    movsd %xmm2, (%rax, %r10, 8)   # y[i] = result
    
    inc %r10
    jmp .loop_i
    
.done:
    vzeroupper
    ret
