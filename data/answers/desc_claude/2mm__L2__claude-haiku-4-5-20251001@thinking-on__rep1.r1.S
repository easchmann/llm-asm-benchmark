.text
.globl mm2

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rsp+8] = B, [rsp+16] = C, [rsp+24] = D (before push)
    
    push %rbp
    mov %rsp, %rbp
    
    # Load stack arguments (now at rbp+16, rbp+24, rbp+32)
    mov 16(%rbp), %r10   # B pointer
    mov 24(%rbp), %r11   # C pointer
    mov 32(%rbp), %r12   # D pointer
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save floating-point arguments on stack
    sub $16, %rsp
    movsd %xmm0, (%rsp)     # alpha
    movsd %xmm1, 8(%rsp)    # beta
    
    # Copy dimension arguments to callee-saved registers
    mov %rdi, %r13  # ni
    mov %rsi, %r14  # nj
    mov %rdx, %r15  # nk
    mov %rcx, %rbx  # nl
    
    # ====== STEP 1: Compute tmp = alpha * A * B ======
    xor %rcx, %rcx      # i = 0
    
.L_step1_i:
    cmp %r13, %rcx
    jge .L_step1_done
    
    xor %rdx, %rdx      # j = 0
    
.L_step1_j:
    cmp %r14, %rdx
    jge .L_step1_next_i
    
    # tmp[i,j] = alpha * sum_k(A[i,k] * B[k,j])
    xorpd %xmm2, %xmm2
    xor %rsi, %rsi      # k = 0
    
.L_step1_k:
    cmp %r15, %rsi
    jge .L_step1_k_done
    
    # Load A[i,k] at index i*nk + k
    mov %rcx, %rax
    imul %r15, %rax
    add %rsi, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Load B[k,j] at index k*nj + j
    mov %rsi, %rax
    imul %r14, %rax
    add %rdx, %rax
    movsd (%r10,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rsi
    jmp .L_step1_k
    
.L_step1_k_done:
    # Multiply sum by alpha
    movsd (%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    # Store tmp[i,j] at index i*nj + j
    mov %rcx, %rax
    imul %r14, %rax
    add %rdx, %rax
    movsd %xmm2, (%r8,%rax,8)
    
    inc %rdx
    jmp .L_step1_j
    
.L_step1_next_i:
    inc %rcx
    jmp .L_step1_i
    
.L_step1_done:
    
    # ====== STEP 2: Compute D = tmp * C + beta * D ======
    xor %rcx, %rcx      # i = 0
    
.L_step2_i:
    cmp %r13, %rcx
    jge .L_step2_done
    
    xor %rdx, %rdx      # j = 0
    
.L_step2_j:
    cmp %rbx, %rdx
    jge .L_step2_next_i
    
    # D[i,j] = sum_k(tmp[i,k] * C[k,j]) + beta * D[i,j]
    xorpd %xmm2, %xmm2
    xor %rsi, %rsi      # k = 0
    
.L_step2_k:
    cmp %r14, %rsi
    jge .L_step2_k_done
    
    # Load tmp[i,k] at index i*nj + k
    mov %rcx, %rax
    imul %r14, %rax
    add %rsi, %rax
    movsd (%r8,%rax,8), %xmm3
    
    # Load C[k,j] at index k*nl + j
    mov %rsi, %rax
    imul %rbx, %rax
    add %rdx, %rax
    movsd (%r11,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rsi
    jmp .L_step2_k
    
.L_step2_k_done:
    # Compute D[i,j] address: i*nl + j
    mov %rcx, %rax
    imul %rbx, %rax
    add %rdx, %rax
    
    # Load D[i,j], multiply by beta, add to sum
    movsd (%r12,%rax,8), %xmm3
    movsd 8(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Store result
    movsd %xmm2, (%r12,%rax,8)
    
    inc %rdx
    jmp .L_step2_j
    
.L_step2_next_i:
    inc %rcx
    jmp .L_step2_i
    
.L_step2_done:
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
