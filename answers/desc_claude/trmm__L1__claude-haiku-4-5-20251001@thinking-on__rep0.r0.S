.section .text
.globl trmm

trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha (double)
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12              # Save callee-saved register
    
    # Check m and n
    cmpq $0, %rdi
    jle .done
    cmpq $0, %rsi
    jle .done
    
    # Broadcast alpha to ymm1 for vector operations
    # ymm1 = [alpha, alpha, alpha, alpha]
    movaps %xmm0, %xmm1
    vshufpd $0, %xmm1, %xmm1, %xmm1    # xmm1 = [alpha, alpha]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # ymm1 = [alpha, alpha, alpha, alpha]
    
    xorq %r9, %r9           # i = 0
    
.loop_i:
    cmpq %rdi, %r9          # i < m?
    jge .done
    
    xorq %r10, %r10         # j = 0
    
.loop_j:
    cmpq %rsi, %r10         # j < n?
    jge .next_i
    
    # Check how many columns remain
    movq %rsi, %rax
    subq %r10, %rax         # rax = n - j (remaining columns)
    
    cmpq $4, %rax           # Can we process 4 columns?
    jl .process_single
    
    # Process 4 columns at once using AVX2
    movq %r9, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    leaq 0(%rcx, %rax, 8), %r11
    vmovupd (%r11), %ymm2   # Load B[i][j..j+3]
    
    vxorpd %ymm3, %ymm3, %ymm3  # Initialize sum to 0
    
    leaq 1(%r9), %r11       # r11 = i+1
    cmpq %rdi, %r11
    jge .apply_alpha_4
    
.loop_k_4:
    cmpq %rdi, %r11         # k < m?
    jge .apply_alpha_4
    
    # Load A[k][i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rdx, %rax, 8), %xmm4
    
    # Broadcast A[k][i] to all 4 doubles in ymm4
    vshufpd $0, %xmm4, %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4
    
    # Load B[k][j..j+3]
    movq %r11, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    leaq 0(%rcx, %rax, 8), %r12
    vmovupd (%r12), %ymm5
    
    # Accumulate: sum += A[k][i] * B[k][j..j+3]
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    
    incq %r11
    jmp .loop_k_4
    
.apply_alpha_4:
    # B[i][j..j+3] = alpha * (B[i][j..j+3] + sum)
    vaddpd %ymm3, %ymm2, %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store result
    movq %r9, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    leaq 0(%rcx, %rax, 8), %r11
    vmovupd %ymm2, (%r11)
    
    addq $4, %r10
    jmp .loop_j
    
.process_single:
    # Process single column with scalar instructions
    movq %r9, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    leaq 0(%rcx, %rax, 8), %r11
    
    # Load B[i][j]
    movsd (%r11), %xmm2
    
    # Initialize sum to 0
    xorpd %xmm3, %xmm3
    
    # Check if k range is non-empty
    leaq 1(%r9), %r11       # r11 = i+1
    cmpq %rdi, %r11
    jge .skip_sum_single
    
.loop_k_single:
    cmpq %rdi, %r11         # k < m?
    jge .skip_sum_single
    
    # Load A[k][i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    movsd (%rdx, %rax, 8), %xmm4
    
    # Load B[k][j]
    movq %r11, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd (%rcx, %rax, 8), %xmm5
    
    # Accumulate: sum += A[k][i] * B[k][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r11
    jmp .loop_k_single
    
.skip_sum_single:
    # B[i][j] = alpha * (B[i][j] + sum)
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    
    # Store result
    movq %r9, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd %xmm2, (%rcx, %rax, 8)
    
    incq %r10
    jmp .loop_j
    
.next_i:
    incq %r9
    jmp .loop_i
    
.done:
    vzeroupper
    popq %r12
    popq %rbp
    ret
