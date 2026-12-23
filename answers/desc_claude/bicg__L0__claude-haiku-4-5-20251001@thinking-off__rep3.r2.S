.globl bicg

.text
.align 16
bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A (pointer)
    # rcx = s (pointer)
    # r8  = q (pointer)
    # r9  = p (pointer)
    # rsp+8 = r (pointer) - before any pushes
    
    # Save the r pointer before modifying stack
    mov 8(%rsp), %r10       # r10 = r (pointer)
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    
    # Initialize s[i] = 0.0 for i in [0, m)
    cmp $0, %rdi
    je .init_s_done
    
    # Use AVX2 to zero s array
    vxorpd %ymm0, %ymm0, %ymm0
    
    mov %rdi, %r11           # r11 = m
    xor %r12, %r12          # r12 = i (index into s)
    
.init_s_loop:
    cmp %r12, %r11
    jle .init_s_done
    
    # How many elements can we process? min(4, m - i)
    mov %r11, %rax
    sub %r12, %rax
    cmp $4, %rax
    jge .init_s_avx
    
    # Scalar loop for remainder
    cmp $0, %rax
    je .init_s_done
    
.init_s_scalar:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %r12, 8)
    add $1, %r12
    jmp .init_s_loop
    
.init_s_avx:
    vmovupd %ymm0, (%rcx, %r12, 8)
    add $4, %r12
    jmp .init_s_loop
    
.init_s_done:
    
    # Main loop: for i in [0, n)
    xor %r12, %r12          # r12 = i (outer loop counter)
    
.outer_loop:
    cmp %r12, %rsi
    jle .outer_loop_done
    
    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8, %r12, 8)
    
    # r[i] is at r10 + r12*8
    movsd (%r10, %r12, 8), %xmm1  # xmm1 = r[i]
    
    # Load q[i] into xmm2
    movsd (%r8, %r12, 8), %xmm2   # xmm2 = q[i] = 0.0
    
    # Inner loop: for j in [0, m)
    xor %r13, %r13          # r13 = j (inner loop counter)
    
.inner_loop:
    cmp %r13, %rdi
    jle .inner_loop_done
    
    # A[i*m + j] = A[i*rdi + j] is at rdx + (i*rdi + j)*8 = rdx + (r12*rdi + r13)*8
    mov %r12, %rax
    imul %rdi, %rax
    add %r13, %rax
    
    # Load A[i*m + j]
    movsd (%rdx, %rax, 8), %xmm3
    
    # s[j] = s[j] + r[i] * A[i*m + j]
    # Load s[j]
    movsd (%rcx, %r13, 8), %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # xmm5 = r[i] * A[i*m + j]
    addsd %xmm5, %xmm4      # xmm4 = s[j] + r[i] * A[i*m + j]
    movsd %xmm4, (%rcx, %r13, 8)
    
    # q[i] = q[i] + A[i*m + j] * p[j]
    # Load p[j]
    movsd (%r9, %r13, 8), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7      # xmm7 = A[i*m + j] * p[j]
    addsd %xmm7, %xmm2      # xmm2 = q[i] + A[i*m + j] * p[j]
    
    add $1, %r13
    jmp .inner_loop
    
.inner_loop_done:
    # Store updated q[i]
    movsd %xmm2, (%r8, %r12, 8)
    
    add $1, %r12
    jmp .outer_loop
    
.outer_loop_done:
    
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
