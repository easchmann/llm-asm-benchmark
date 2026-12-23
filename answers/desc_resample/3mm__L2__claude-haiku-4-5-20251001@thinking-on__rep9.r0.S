.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save first 6 arguments to callee-saved registers
    mov %rdi, %r12  # ni
    mov %rsi, %r13  # nj
    mov %rdx, %r14  # nk
    mov %rcx, %r15  # nl
    mov %r8, %rbx   # nm
    mov %r9, %r10   # E
    
    # Load remaining arguments from stack
    mov 16(%rbp), %r8   # A
    mov 24(%rbp), %r9   # B
    mov 32(%rbp), %rdi  # F
    mov 40(%rbp), %rsi  # C
    mov 48(%rbp), %rdx  # D
    mov 56(%rbp), %rcx  # G
    
    # Save pointers on stack
    sub $48, %rsp
    mov %r8, 0(%rsp)    # A
    mov %r9, 8(%rsp)    # B
    mov %rdi, 16(%rsp)  # F
    mov %rsi, 24(%rsp)  # C
    mov %rdx, 32(%rsp)  # D
    mov %rcx, 40(%rsp)  # G
    
    # Phase 1: E = A * B (ni x nk) * (nk x nj) = ni x nj
    xor %r11, %r11      # i = 0
.L_phase1_i:
    cmp %r12, %r11
    jge .L_phase1_done
    
    xor %rax, %rax      # j = 0
.L_phase1_j:
    cmp %r13, %rax
    jge .L_phase1_i_next
    
    pxor %xmm0, %xmm0   # E[i,j] accumulator
    xor %rcx, %rcx      # k = 0
    
.L_phase1_k:
    cmp %r14, %rcx
    jge .L_phase1_k_done
    
    # A[i,k] index: i*nk + k
    mov %r11, %rdx
    imul %r14, %rdx
    add %rcx, %rdx
    mov 0(%rsp), %r9
    movsd (%r9,%rdx,8), %xmm1
    
    # B[k,j] index: k*nj + j
    mov %rcx, %r8
    imul %r13, %r8
    add %rax, %r8
    mov 8(%rsp), %r9
    movsd (%r9,%r8,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_phase1_k
    
.L_phase1_k_done:
    # Store E[i,j] at index i*nj + j
    mov %r11, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    movsd %xmm0, (%r10,%rdx,8)
    
    inc %rax
    jmp .L_phase1_j
    
.L_phase1_i_next:
    inc %r11
    jmp .L_phase1_i
    
.L_phase1_done:
    # Phase 2: F = C * D (nj x nm) * (nm x nl) = nj x nl
    xor %r11, %r11      # i = 0
.L_phase2_i:
    cmp %r13, %r11
    jge .L_phase2_done
    
    xor %rax, %rax      # j = 0
.L_phase2_j:
    cmp %r15, %rax
    jge .L_phase2_i_next
    
    pxor %xmm0, %xmm0   # F[i,j] accumulator
    xor %rcx, %rcx      # k = 0
    
.L_phase2_k:
    cmp %rbx, %rcx
    jge .L_phase2_k_done
    
    # C[i,k] index: i*nm + k
    mov %r11, %rdx
    imul %rbx, %rdx
    add %rcx, %rdx
    mov 24(%rsp), %r9
    movsd (%r9,%rdx,8), %xmm1
    
    # D[k,j] index: k*nl + j
    mov %rcx, %r8
    imul %r15, %r8
    add %rax, %r8
    mov 32(%rsp), %r9
    movsd (%r9,%r8,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_phase2_k
    
.L_phase2_k_done:
    # Store F[i,j] at index i*nl + j
    mov %r11, %rdx
    imul %r15, %rdx
    add %rax, %rdx
    mov 16(%rsp), %r9
    movsd %xmm0, (%r9,%rdx,8)
    
    inc %rax
    jmp .L_phase2_j
    
.L_phase2_i_next:
    inc %r11
    jmp .L_phase2_i
    
.L_phase2_done:
    # Phase 3: G = E * F (ni x nj) * (nj x nl) = ni x nl
    xor %r11, %r11      # i = 0
.L_phase3_i:
    cmp %r12, %r11
    jge .L_phase3_done
    
    xor %rax, %rax      # j = 0
.L_phase3_j:
    cmp %r15, %rax
    jge .L_phase3_i_next
    
    pxor %xmm0, %xmm0   # G[i,j] accumulator
    xor %rcx, %rcx      # k = 0
    
.L_phase3_k:
    cmp %r13, %rcx
    jge .L_phase3_k_done
    
    # E[i,k] index: i*nj + k
    mov %r11, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r10,%rdx,8), %xmm1
    
    # F[k,j] index: k*nl + j
    mov %rcx, %r8
    imul %r15, %r8
    add %rax, %r8
    mov 16(%rsp), %r9
    movsd (%r9,%r8,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_phase3_k
    
.L_phase3_k_done:
    # Store G[i,j] at index i*nl + j
    mov %r11, %rdx
    imul %r15, %rdx
    add %rax, %rdx
    mov 40(%rsp), %r9
    movsd %xmm0, (%r9,%rdx,8)
    
    inc %rax
    jmp .L_phase3_j
    
.L_phase3_i_next:
    inc %r11
    jmp .L_phase3_i
    
.L_phase3_done:
    # Epilogue
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
