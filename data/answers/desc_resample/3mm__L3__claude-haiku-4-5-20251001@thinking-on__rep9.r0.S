.globl mm3
mm3:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Stack layout after pushes:
    # [rsp+40] = return address
    # [rsp+48] = A (const double *)
    # [rsp+56] = B (const double *)
    # [rsp+64] = F (double *)
    # [rsp+72] = C (const double *)
    # [rsp+80] = D (const double *)
    # [rsp+88] = G (double *)
    
    # Arguments in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E (double *)
    
    # Phase 1: E = A * B
    # A is ni x nk, B is nk x nj, result E is ni x nj
    xor %rbx, %rbx           # i = 0
ab_i_loop:
    cmp %rdi, %rbx
    jge ab_done
    
    xor %r10, %r10           # j = 0
ab_j_loop:
    cmp %rsi, %r10
    jge ab_next_i
    
    xorpd %xmm0, %xmm0      # accumulator = 0.0
    
    xor %r11, %r11           # k = 0
ab_k_loop:
    cmp %rdx, %r11
    jge ab_store
    
    # Load A[i*nk + k]
    mov %rbx, %rax
    imul %rdx, %rax
    add %r11, %rax
    mov 48(%rsp), %r12
    movsd (%r12,%rax,8), %xmm1
    
    # Load B[k*nj + j]
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    mov 56(%rsp), %r12
    movsd (%r12,%rax,8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp ab_k_loop
    
ab_store:
    # Store E[i*nj + j]
    mov %rbx, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r10
    jmp ab_j_loop
    
ab_next_i:
    inc %rbx
    jmp ab_i_loop
    
ab_done:
    # Phase 2: F = C * D
    # C is nj x nm, D is nm x nl, result F is nj x nl
    xor %rbx, %rbx           # i = 0
cd_i_loop:
    cmp %rsi, %rbx
    jge cd_done
    
    xor %r10, %r10           # j = 0
cd_j_loop:
    cmp %rcx, %r10
    jge cd_next_i
    
    xorpd %xmm0, %xmm0      # accumulator = 0.0
    
    xor %r11, %r11           # k = 0
cd_k_loop:
    cmp %r8, %r11
    jge cd_store
    
    # Load C[i*nm + k]
    mov %rbx, %rax
    imul %r8, %rax
    add %r11, %rax
    mov 72(%rsp), %r12
    movsd (%r12,%rax,8), %xmm1
    
    # Load D[k*nl + j]
    mov %r11, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov 80(%rsp), %r12
    movsd (%r12,%rax,8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp cd_k_loop
    
cd_store:
    # Store F[i*nl + j]
    mov %rbx, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov 64(%rsp), %r12
    movsd %xmm0, (%r12,%rax,8)
    
    inc %r10
    jmp cd_j_loop
    
cd_next_i:
    inc %rbx
    jmp cd_i_loop
    
cd_done:
    # Phase 3: G = E * F
    # E is ni x nj, F is nj x nl, result G is ni x nl
    xor %rbx, %rbx           # i = 0
ef_i_loop:
    cmp %rdi, %rbx
    jge ef_done
    
    xor %r10, %r10           # j = 0
ef_j_loop:
    cmp %rcx, %r10
    jge ef_next_i
    
    xorpd %xmm0, %xmm0      # accumulator = 0.0
    
    xor %r11, %r11           # k = 0
ef_k_loop:
    cmp %rsi, %r11
    jge ef_store
    
    # Load E[i*nj + k]
    mov %rbx, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd (%r9,%rax,8), %xmm1
    
    # Load F[k*nl + j]
    mov %r11, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov 64(%rsp), %r12
    movsd (%r12,%rax,8), %xmm2
    
    # Accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp ef_k_loop
    
ef_store:
    # Store G[i*nl + j]
    mov %rbx, %rax
    imul %rcx, %rax
    add %r10, %rax
    mov 88(%rsp), %r12
    movsd %xmm0, (%r12,%rax,8)
    
    inc %r10
    jmp ef_j_loop
    
ef_next_i:
    inc %rbx
    jmp ef_i_loop
    
ef_done:
    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
