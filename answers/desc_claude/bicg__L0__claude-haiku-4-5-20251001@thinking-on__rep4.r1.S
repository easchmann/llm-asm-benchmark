.globl bicg
bicg:
    pushq %rbx
    pushq %r12
    
    # Arguments (System V x86-64):
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # r is at 24(%rsp) (after two pushes)
    
    # Initialize s array to 0
    xorpd %xmm0, %xmm0  # xmm0 = 0.0
    xorq %rax, %rax      # rax = 0
    
.L_init_s:
    cmpq %rdi, %rax      # compare rax with m
    jge .L_init_s_done
    movsd %xmm0, (%rcx, %rax, 8)  # s[rax] = 0.0
    addq $1, %rax
    jmp .L_init_s
    
.L_init_s_done:
    movq 24(%rsp), %r10   # r10 = r
    xorq %r11, %r11      # r11 = i = 0
    
.L_outer:
    cmpq %rsi, %r11      # compare i with n
    jge .L_done
    
    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8, %r11, 8)
    
    # Load r[i]
    movsd (%r10, %r11, 8), %xmm1
    
    # Calculate row offset: i*m
    movq %r11, %rax
    imulq %rdi, %rax
    
    # Inner loop over j
    xorq %r12, %r12      # r12 = j = 0
    
.L_inner:
    cmpq %rdi, %r12      # compare j with m
    jge .L_inner_done
    
    # Calculate index for A[i*m + j]
    movq %rax, %rbx
    addq %r12, %rbx
    
    # Load A[i*m + j]
    movsd (%rdx, %rbx, 8), %xmm2
    
    # s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %r12, 8), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx, %r12, 8)
    
    # q[i] += A[i*m + j] * p[j]
    movsd (%r9, %r12, 8), %xmm4
    movsd (%r8, %r11, 8), %xmm5
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm5
    movsd %xmm5, (%r8, %r11, 8)
    
    addq $1, %r12
    jmp .L_inner
    
.L_inner_done:
    addq $1, %r11
    jmp .L_outer
    
.L_done:
    popq %r12
    popq %rbx
    ret
