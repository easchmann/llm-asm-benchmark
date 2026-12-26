    .globl atax
    .text

atax:
    # m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9
    # Save m since we'll clobber rdi
    mov %rdi, %rax          # rax = m (row count)
    
    # Clear y: zero out n elements
    xor %r10d, %r10d        # j = 0
    mov %rsi, %r11
    and $-4, %r11           # r11 = n & ~3 (vector count)
    test %r11, %r11
    jz .clear_y_scalar_init
    
.clear_y_vector:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    add $4, %r10
    cmp %r11, %r10
    jl .clear_y_vector
    
.clear_y_scalar_init:
    cmp %rsi, %r10
    jge .clear_y_done
    
.clear_y_scalar_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%r10,8)
    inc %r10
    cmp %rsi, %r10
    jl .clear_y_scalar_loop
    
.clear_y_done:
    # Outer row loop
    xor %r9, %r9            # tmp pointer offset (row index * 8)
    xor %rdi, %rdi          # row counter i = 0
    
.row_loop:
    cmp %rax, %rdi
    jge .row_loop_end
    
    # Compute dot product s = sum_j A[i][j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0   # accumulate partial sums
    xor %r10d, %r10d             # j = 0
    
    test %r11, %r11
    jz .dot_scalar_init
    
.dot_vector:
    vmovupd (%rdx,%r10,8), %ymm1      # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm2      # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %r10
    cmp %r11, %r10
    jl .dot_vector
    
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm3             # xmm3 = s (lower 64 bits)
    jmp .dot_scalar_check
    
.dot_scalar_init:
    vxorpd %xmm3, %xmm3, %xmm3       # s = 0
    
.dot_scalar_check:
    cmp %rsi, %r10
    jge .store_tmp
    
.dot_scalar_loop:
    vmovsd (%rdx,%r10,8), %xmm1      # A[i][j]
    vmovsd (%rcx,%r10,8), %xmm2      # x[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    inc %r10
    cmp %rsi, %r10
    jl .dot_scalar_loop
    
.store_tmp:
    vmovsd %xmm3, (%r9)              # tmp[i] = s
    
    # Update y[j] += A[i][j] * s for all j
    vbroadcastsd (%r9), %ymm4        # broadcast s
    xor %r10d, %r10d                 # j = 0
    
    test %r11, %r11
    jz .update_scalar_init
    
.update_vector:
    vmovupd (%rdx,%r10,8), %ymm1     # A[i][j..j+3]
    vmulpd %ymm4, %ymm1, %ymm1       # A[i][j..j+3] * s
    vmovupd (%r8,%r10,8), %ymm2      # y[j..j+3]
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    add $4, %r10
    cmp %r11, %r10
    jl .update_vector
    jmp .update_scalar_check
    
.update_scalar_init:
    # nothing needed
            
.update_scalar_check:
    cmp %rsi, %r10
    jge .next_row
    
.update_scalar_loop:
    vmovsd (%rdx,%r10,8), %xmm1      # A[i][j]
    vmulsd %xmm3, %xmm1, %xmm1       # A[i][j] * s
    vmovsd (%r8,%r10,8), %xmm2       # y[j]
    vaddsd %xmm1, %xmm2, %xmm1
    vmovsd %xmm1, (%r8,%r10,8)
    inc %r10
    cmp %rsi, %r10
    jl .update_scalar_loop
    
.next_row:
    # Advance A pointer: 8 * n bytes
    imul $8, %rsi, %r10
    add %r10, %rdx                   # rdx += 8*n
    add $8, %r9                      # tmp pointer += 8
    inc %rdi                         # i++
    jmp .row_loop
    
.row_loop_end:
    vzeroupper
    ret
