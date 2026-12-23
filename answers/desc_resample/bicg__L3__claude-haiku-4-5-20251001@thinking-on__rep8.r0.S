.globl bicg

bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r11      # r11 = m
    mov %rsi, %r12      # r12 = n
    mov %rdx, %r13      # r13 = A
    mov %rcx, %r14      # r14 = s
    mov %r8, %r15       # r15 = q
    mov 48(%rsp), %r10  # r10 = r (7th arg, after 5 pushes: 5*8 + 8 = 48)
    # r9 = p (already set)
    
    # Compute q = A * p
    xor %rcx, %rcx      # i = 0
    
.loop_q_i:
    cmp %rcx, %r12
    jge .done_q
    
    pxor %xmm0, %xmm0   # q[i] accumulator = 0
    
    xor %rax, %rax      # j = 0
    
.loop_q_j:
    cmp %rax, %r11
    jge .done_q_j
    
    # Compute index: i*m + j
    mov %rcx, %rbx
    imul %r11, %rbx     # rbx = i*m
    add %rax, %rbx      # rbx = i*m + j
    
    # Load A[i*m + j] and p[j]
    movsd (%r13, %rbx, 8), %xmm1
    movsd (%r9, %rax, 8), %xmm2
    
    # q[i] += A[i*m + j] * p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_q_j
    
.done_q_j:
    movsd %xmm0, (%r15, %rcx, 8)
    
    inc %rcx
    jmp .loop_q_i
    
.done_q:
    
    # Compute s = A^T * r
    xor %rcx, %rcx      # j = 0
    
.loop_s_j:
    cmp %rcx, %r11
    jge .done_s
    
    pxor %xmm0, %xmm0   # s[j] accumulator = 0
    
    xor %rax, %rax      # i = 0
    
.loop_s_i:
    cmp %rax, %r12
    jge .done_s_i
    
    # Compute index: i*m + j
    mov %rax, %rbx
    imul %r11, %rbx     # rbx = i*m
    add %rcx, %rbx      # rbx = i*m + j
    
    # Load A[i*m + j] and r[i]
    movsd (%r13, %rbx, 8), %xmm1
    movsd (%r10, %rax, 8), %xmm2
    
    # s[j] += A[i*m + j] * r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .loop_s_i
    
.done_s_i:
    movsd %xmm0, (%r14, %rcx, 8)
    
    inc %rcx
    jmp .loop_s_j
    
.done_s:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
