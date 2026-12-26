.globl mm3
.type mm3, @function
mm3:
    # Allocate space for storing all parameters
    sub $96, %rsp
    
    # Save register arguments to stack
    mov %rdi, 0(%rsp)    # ni
    mov %rsi, 8(%rsp)    # nj
    mov %rdx, 16(%rsp)   # nk
    mov %rcx, 24(%rsp)   # nl
    mov %r8, 32(%rsp)    # nm
    mov %r9, 40(%rsp)    # *E
    
    # Load stack arguments and save them
    mov 104(%rsp), %rax
    mov %rax, 48(%rsp)   # *A
    mov 112(%rsp), %rax
    mov %rax, 56(%rsp)   # *B
    mov 120(%rsp), %rax
    mov %rax, 64(%rsp)   # *F
    mov 128(%rsp), %rax
    mov %rax, 72(%rsp)   # *C
    mov 136(%rsp), %rax
    mov %rax, 80(%rsp)   # *D
    mov 144(%rsp), %rax
    mov %rax, 88(%rsp)   # *G
    
    # Compute E = A * B (ni x nj matrix)
    xor %r8, %r8         # i = 0
.loop_E_i:
    cmp %r8, 0(%rsp)
    jge .done_E
    xor %r9, %r9         # j = 0
.loop_E_j:
    cmp %r9, 8(%rsp)
    jge .done_E_j
    
    mov %r8, %rax
    imul 8(%rsp), %rax   # rax = i * nj
    add %r9, %rax        # rax = i*nj + j
    xorpd %xmm0, %xmm0   # sum = 0
    xor %r10, %r10       # k = 0
.loop_E_k:
    cmp %r10, 16(%rsp)
    jge .done_E_k
    
    mov %r8, %rcx
    imul 16(%rsp), %rcx  # rcx = i*nk + k
    add %r10, %rcx
    mov 48(%rsp), %rsi
    movsd (%rsi,%rcx,8), %xmm1
    
    mov %r10, %rcx
    imul 8(%rsp), %rcx   # rcx = k*nj + j
    add %r9, %rcx
    mov 56(%rsp), %rsi
    movsd (%rsi,%rcx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r10
    jmp .loop_E_k
.done_E_k:
    mov 40(%rsp), %rsi
    movsd %xmm0, (%rsi,%rax,8)
    inc %r9
    jmp .loop_E_j
.done_E_j:
    inc %r8
    jmp .loop_E_i
.done_E:
    
    # Compute F = C * D (nj x nl matrix)
    xor %r8, %r8         # i = 0
.loop_F_i:
    cmp %r8, 8(%rsp)
    jge .done_F
    xor %r9, %r9         # j = 0
.loop_F_j:
    cmp %r9, 24(%rsp)
    jge .done_F_j
    
    mov %r8, %rax
    imul 24(%rsp), %rax  # rax = i*nl + j
    add %r9, %rax
    xorpd %xmm0, %xmm0   # sum = 0
    xor %r10, %r10       # k = 0
.loop_F_k:
    cmp %r10, 32(%rsp)
    jge .done_F_k
    
    mov %r8, %rcx
    imul 32(%rsp), %rcx  # rcx = i*nm + k
    add %r10, %rcx
    mov 72(%rsp), %rsi
    movsd (%rsi,%rcx,8), %xmm1
    
    mov %r10, %rcx
    imul 24(%rsp), %rcx  # rcx = k*nl + j
    add %r9, %rcx
    mov 80(%rsp), %rsi
    movsd (%rsi,%rcx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r10
    jmp .loop_F_k
.done_F_k:
    mov 64(%rsp), %rsi
    movsd %xmm0, (%rsi,%rax,8)
    inc %r9
    jmp .loop_F_j
.done_F_j:
    inc %r8
    jmp .loop_F_i
.done_F:
    
    # Compute G = E * F (ni x nl matrix)
    xor %r8, %r8         # i = 0
.loop_G_i:
    cmp %r8, 0(%rsp)
    jge .done_G
    xor %r9, %r9         # j = 0
.loop_G_j:
    cmp %r9, 24(%rsp)
    jge .done_G_j
    
    mov %r8, %rax
    imul 24(%rsp), %rax  # rax = i*nl + j
    add %r9, %rax
    xorpd %xmm0, %xmm0   # sum = 0
    xor %r10, %r10       # k = 0
.loop_G_k:
    cmp %r10, 8(%rsp)
    jge .done_G_k
    
    mov %r8, %rcx
    imul 8(%rsp), %rcx   # rcx = i*nj + k
    add %r10, %rcx
    mov 40(%rsp), %rsi
    movsd (%rsi,%rcx,8), %xmm1
    
    mov %r10, %rcx
    imul 24(%rsp), %rcx  # rcx = k*nl + j
    add %r9, %rcx
    mov 64(%rsp), %rsi
    movsd (%rsi,%rcx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r10
    jmp .loop_G_k
.done_G_k:
    mov 88(%rsp), %rsi
    movsd %xmm0, (%rsi,%rax,8)
    inc %r9
    jmp .loop_G_j
.done_G_j:
    inc %r8
    jmp .loop_G_i
.done_G:
    
    add $96, %rsp
    ret
