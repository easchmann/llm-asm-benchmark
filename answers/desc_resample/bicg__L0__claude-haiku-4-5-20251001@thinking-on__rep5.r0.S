.globl bicg
.text
bicg:
    push %rbx
    push %r12
    push %r13
    
    # Initialize s to 0
    xorq %rax, %rax
    xorpd %xmm0, %xmm0
    
loop_init_s:
    cmp %rax, %rdi
    jge init_s_done
    movsd %xmm0, (%rcx,%rax,8)
    addq $1, %rax
    jmp loop_init_s
    
init_s_done:
    xorq %rax, %rax
    movq 32(%rsp), %r10         # r10 = r (7th argument on stack)
    
loop_i:
    cmp %rax, %rsi              # i < n?
    jge loop_i_done
    
    # Initialize q[i] = 0.0
    movsd %xmm0, (%r8,%rax,8)
    
    # Compute row offset: i*m
    movq %rax, %r11
    imulq %rdi, %r11
    
    # Load r[i]
    movsd (%r10,%rax,8), %xmm1
    
    # Inner loop: j = 0 to m-1
    xorq %rbx, %rbx
    
loop_j:
    cmp %rbx, %rdi              # j < m?
    jge loop_j_done
    
    # Calculate element offset: i*m + j
    movq %r11, %r12
    addq %rbx, %r12
    
    # Load A[i*m+j]
    movsd (%rdx,%r12,8), %xmm2
    
    # Load s[j] and p[j] in parallel
    movsd (%rcx,%rbx,8), %xmm3
    movsd (%r9,%rbx,8), %xmm4
    
    # s[j] += r[i] * A[i*m+j]
    movsd %xmm2, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, (%rcx,%rbx,8)
    
    # q[i] += A[i*m+j] * p[j]
    mulsd %xmm4, %xmm2
    movsd (%r8,%rax,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8,%rax,8)
    
    addq $1, %rbx
    jmp loop_j
    
loop_j_done:
    addq $1, %rax
    jmp loop_i
    
loop_i_done:
    pop %r13
    pop %r12
    pop %rbx
    ret
