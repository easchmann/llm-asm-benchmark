.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $48, %rsp
    
    # Load additional parameters from stack
    mov 16(%rbp), %r10      # A
    mov 24(%rbp), %r11      # B
    mov 32(%rbp), %r12      # F
    mov 40(%rbp), %r13      # C
    mov 48(%rbp), %r14      # D
    mov 56(%rbp), %r15      # G
    
    # Save parameters on local stack for repeated access
    mov %rdi, 0(%rsp)       # ni
    mov %rsi, 8(%rsp)       # nj
    mov %rdx, 16(%rsp)      # nk
    mov %rcx, 24(%rsp)      # nl
    mov %r8, 32(%rsp)       # nm
    mov %r9, 40(%rsp)       # E
    
    # ========== Compute E = A * B ==========
    xor %rdi, %rdi          # i = 0
.E_loop_i:
    cmp 0(%rsp), %rdi       # while i < ni
    jge .E_done
    
    xor %rsi, %rsi          # j = 0
.E_loop_j:
    cmp 8(%rsp), %rsi       # while j < nj
    jge .E_loop_j_done
    
    xorpd %xmm0, %xmm0     # sum = 0
    xor %rdx, %rdx          # k = 0
.E_loop_k:
    cmp 16(%rsp), %rdx      # while k < nk
    jge .E_loop_k_done
    
    # Load A[i*nk + k]
    mov %rdi, %rax
    mov 16(%rsp), %rcx
    imul %rcx, %rax
    add %rdx, %rax
    movsd (%r10,%rax,8), %xmm1
    
    # Load B[k*nj + j]
    mov %rdx, %rbx
    mov 8(%rsp), %rcx
    imul %rcx, %rbx
    add %rsi, %rbx
    movsd (%r11,%rbx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .E_loop_k
    
.E_loop_k_done:
    # Store E[i*nj + j]
    mov %rdi, %rax
    mov 8(%rsp), %rcx
    imul %rcx, %rax
    add %rsi, %rax
    mov 40(%rsp), %r9
    movsd %xmm0, (%r9,%rax,8)
    
    inc %rsi
    jmp .E_loop_j
    
.E_loop_j_done:
    inc %rdi
    jmp .E_loop_i
    
.E_done:
    # ========== Compute F = C * D ==========
    xor %rdi, %rdi          # i = 0
.F_loop_i:
    cmp 8(%rsp), %rdi       # while i < nj
    jge .F_done
    
    xor %rsi, %rsi          # j = 0
.F_loop_j:
    cmp 24(%rsp), %rsi      # while j < nl
    jge .F_loop_j_done
    
    xorpd %xmm0, %xmm0     # sum = 0
    xor %rdx, %rdx          # k = 0
.F_loop_k:
    cmp 32(%rsp), %rdx      # while k < nm
    jge .F_loop_k_done
    
    # Load C[i*nm + k]
    mov %rdi, %rax
    mov 32(%rsp), %rcx
    imul %rcx, %rax
    add %rdx, %rax
    movsd (%r13,%rax,8), %xmm1
    
    # Load D[k*nl + j]
    mov %rdx, %rbx
    mov 24(%rsp), %rcx
    imul %rcx, %rbx
    add %rsi, %rbx
    movsd (%r14,%rbx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .F_loop_k
    
.F_loop_k_done:
    # Store F[i*nl + j]
    mov %rdi, %rax
    mov 24(%rsp), %rcx
    imul %rcx, %rax
    add %rsi, %rax
    movsd %xmm0, (%r12,%rax,8)
    
    inc %rsi
    jmp .F_loop_j
    
.F_loop_j_done:
    inc %rdi
    jmp .F_loop_i
    
.F_done:
    # ========== Compute G = E * F ==========
    xor %rdi, %rdi          # i = 0
.G_loop_i:
    cmp 0(%rsp), %rdi       # while i < ni
    jge .G_done
    
    xor %rsi, %rsi          # j = 0
.G_loop_j:
    cmp 24(%rsp), %rsi      # while j < nl
    jge .G_loop_j_done
    
    xorpd %xmm0, %xmm0     # sum = 0
    xor %rdx, %rdx          # k = 0
.G_loop_k:
    cmp 8(%rsp), %rdx       # while k < nj
    jge .G_loop_k_done
    
    # Load E[i*nj + k]
    mov %rdi, %rax
    mov 8(%rsp), %rcx
    imul %rcx, %rax
    add %rdx, %rax
    mov 40(%rsp), %r9
    movsd (%r9,%rax,8), %xmm1
    
    # Load F[k*nl + j]
    mov %rdx, %rbx
    mov 24(%rsp), %rcx
    imul %rcx, %rbx
    add %rsi, %rbx
    movsd (%r12,%rbx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .G_loop_k
    
.G_loop_k_done:
    # Store G[i*nl + j]
    mov %rdi, %rax
    mov 24(%rsp), %rcx
    imul %rcx, %rax
    add %rsi, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %rsi
    jmp .G_loop_j
    
.G_loop_j_done:
    inc %rdi
    jmp .G_loop_i
    
.G_done:
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
