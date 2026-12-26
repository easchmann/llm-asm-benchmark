    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Arguments:
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   rcx = nl
    #   xmm0 = alpha
    #   xmm1 = beta
    #   r8  = tmp
    #   r9  = A
    #   stack: B  = 8(%rsp) at entry
    #          C  = 16(%rsp)
    #          D  = 24(%rsp)

    push   %rbp
    mov    %rsp, %rbp
    
    # After push rbp:
    #   rbp = old rsp - 8
    #   B at 16(%rbp), C at 24(%rbp), D at 32(%rbp)
    
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    # Store args in callee-saved regs
    mov    %rdi, %r12              # ni
    mov    %rsi, %r13              # nj
    mov    %rdx, %r14              # nk
    mov    %rcx, %r15              # nl
    
    # Save alpha, beta
    vmovsd %xmm0, -8(%rsp)
    vmovsd %xmm1, -16(%rsp)
    
    # Load pointers
    mov    16(%rbp), %rax          # B
    mov    %rax, -24(%rsp)
    mov    24(%rbp), %rax          # C
    mov    %rax, -32(%rsp)
    mov    32(%rbp), %rax          # D
    mov    %rax, -40(%rsp)
    
    # Save alpha, beta as doubles
    vmovsd -8(%rsp), %xmm10        # alpha
    vmovsd -16(%rsp), %xmm11       # beta
    
    # ---- Step 1: tmp = alpha * A * B  (ni x nj)
    xor    %rbp, %rbp              # i = 0
.L_i_loop:
    cmp    %r12, %rbp
    jge    .L_done_tmp
    
    xor    %rbx, %rbx              # j = 0
.L_j_loop:
    cmp    %r13, %rbx
    jge    .L_next_i
    
    vxorpd %xmm0, %xmm0, %xmm0     # acc = 0.0
    xor    %rcx, %rcx              # k = 0
.L_k_loop:
    cmp    %r14, %rcx
    jge    .L_store_tmp
    
    # Load A[i*nk + k]
    mov    %rbp, %rax
    imul   %r14, %rax
    add    %rcx, %rax
    vmovsd (%r9,%rax,8), %xmm1
    
    # Load B[k*nj + j]
    mov    %rcx, %rax
    imul   %r13, %rax
    add    %rbx, %rax
    vmovsd -24(%rsp), %r10
    vmovsd (%r10,%rax,8), %xmm2
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc    %rcx
    jmp    .L_k_loop
    
.L_store_tmp:
    vmulsd %xmm10, %xmm0, %xmm0    # scale by alpha
    mov    %rbp, %rax
    imul   %r13, %rax
    add    %rbx, %rax
    vmovsd %xmm0, (%r8,%rax,8)     # store to tmp
    
    inc    %rbx
    jmp    .L_j_loop
.L_next_i:
    inc    %rbp
    jmp    .L_i_loop
.L_done_tmp:

    # ---- Step 2: D = beta*D + tmp * C  (ni x nl)
    mov    -24(%rsp), %rax         # B pointer (not needed here, free up)
    mov    -32(%rsp), %r14         # C
    mov    -40(%rsp), %r15         # D
    
    xor    %rbp, %rbp              # i = 0
.L_i2:
    cmp    %r12, %rbp
    jge    .L_finish
    
    xor    %rbx, %rbx              # l = 0
.L_l2:
    cmp    %r15, %rbx
    jge    .L_next_i2
    
    vxorpd %xmm0, %xmm0, %xmm0     # acc = 0.0
    xor    %rcx, %rcx              # j = 0
.L_j2:
    cmp    %r13, %rcx
    jge    .L_update_D
    
    # tmp[i*nj + j]
    mov    %rbp, %rax
    imul   %r13, %rax
    add    %rcx, %rax
    vmovsd (%r8,%rax,8), %xmm1
    
    # C[j*nl + l]
    mov    %rcx, %rax
    imul   %r15, %rax
    add    %rbx, %rax
    vmovsd (%r14,%rax,8), %xmm2
    
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc    %rcx
    jmp    .L_j2
    
.L_update_D:
    # Load D[i*nl + l]
    mov    %rbp, %rax
    imul   %r15, %rax
    add    %rbx, %rax
    vmovsd (%r15,%rax,8), %xmm3
    
    vmulsd %xmm11, %xmm3, %xmm3    # beta * D
    vaddsd %xmm3, %xmm0, %xmm0     # + tmp*C
    vmovsd %xmm0, (%r15,%rax,8)    # store
    
    inc    %rbx
    jmp    .L_l2
.L_next_i2:
    inc    %rbp
    jmp    .L_i2
.L_finish:

    # Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret
    .size mm2, .-mm2
