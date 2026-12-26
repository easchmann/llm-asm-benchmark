.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save matrix pointers and dimensions to stack
    movq %r9, -8(%rbp)        # E
    movq 16(%rbp), %r9
    movq %r9, -16(%rbp)       # A
    movq 24(%rbp), %r9
    movq %r9, -24(%rbp)       # B
    movq %rdi, -32(%rbp)      # ni
    movq %rsi, -40(%rbp)      # nj
    movq %rdx, -48(%rbp)      # nk
    movq %rcx, -56(%rbp)      # nl
    movq %r8, -64(%rbp)       # nm
    
    # Load remaining matrix pointers into callee-saved registers
    movq 32(%rbp), %r12       # F
    movq 40(%rbp), %r13       # C
    movq 48(%rbp), %r14       # D
    movq 56(%rbp), %r15       # G
    
    # Phase 1: E = A * B (ni x nk) * (nk x nj) = (ni x nj)
    xorq %rbx, %rbx           # i = 0
.P1_i_loop:
    cmpq -32(%rbp), %rbx      # i < ni?
    jge .P1_done
    
    xorq %r8, %r8             # j = 0
.P1_j_loop:
    cmpq -40(%rbp), %r8       # j < nj?
    jge .P1_i_next
    
    movq %rbx, %rcx
    imulq -40(%rbp), %rcx     # i * nj
    addq %r8, %rcx            # + j
    
    pxor %xmm0, %xmm0        # accumulator = 0
    
    xorq %r9, %r9             # k = 0
.P1_k_loop:
    cmpq -48(%rbp), %r9       # k < nk?
    jge .P1_k_done
    
    movq %rbx, %rax
    imulq -48(%rbp), %rax     # i * nk
    addq %r9, %rax            # + k
    
    movq %r9, %rdx
    imulq -40(%rbp), %rdx     # k * nj
    addq %r8, %rdx            # + j
    
    movq -16(%rbp), %r10      # A pointer
    movsd (%r10,%rax,8), %xmm1
    
    movq -24(%rbp), %r10      # B pointer
    movsd (%r10,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r9
    jmp .P1_k_loop
    
.P1_k_done:
    movq -8(%rbp), %r10       # E pointer
    movsd %xmm0, (%r10,%rcx,8)
    
    incq %r8
    jmp .P1_j_loop
    
.P1_i_next:
    incq %rbx
    jmp .P1_i_loop
    
.P1_done:
    # Phase 2: F = C * D (nj x nm) * (nm x nl) = (nj x nl)
    xorq %rbx, %rbx           # i = 0
.P2_i_loop:
    cmpq -40(%rbp), %rbx      # i < nj?
    jge .P2_done
    
    xorq %r8, %r8             # j = 0
.P2_j_loop:
    cmpq -56(%rbp), %r8       # j < nl?
    jge .P2_i_next
    
    movq %rbx, %rcx
    imulq -56(%rbp), %rcx     # i * nl
    addq %r8, %rcx            # + j
    
    pxor %xmm0, %xmm0        # accumulator = 0
    
    xorq %r9, %r9             # k = 0
.P2_k_loop:
    cmpq -64(%rbp), %r9       # k < nm?
    jge .P2_k_done
    
    movq %rbx, %rax
    imulq -64(%rbp), %rax     # i * nm
    addq %r9, %rax            # + k
    
    movq %r9, %rdx
    imulq -56(%rbp), %rdx     # k * nl
    addq %r8, %rdx            # + j
    
    movsd (%r13,%rax,8), %xmm1
    movsd (%r14,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r9
    jmp .P2_k_loop
    
.P2_k_done:
    movsd %xmm0, (%r12,%rcx,8)
    
    incq %r8
    jmp .P2_j_loop
    
.P2_i_next:
    incq %rbx
    jmp .P2_i_loop
    
.P2_done:
    # Phase 3: G = E * F (ni x nj) * (nj x nl) = (ni x nl)
    xorq %rbx, %rbx           # i = 0
.P3_i_loop:
    cmpq -32(%rbp), %rbx      # i < ni?
    jge .P3_done
    
    xorq %r8, %r8             # j = 0
.P3_j_loop:
    cmpq -56(%rbp), %r8       # j < nl?
    jge .P3_i_next
    
    movq %rbx, %rcx
    imulq -56(%rbp), %rcx     # i * nl
    addq %r8, %rcx            # + j
    
    pxor %xmm0, %xmm0        # accumulator = 0
    
    xorq %r9, %r9             # k = 0
.P3_k_loop:
    cmpq -40(%rbp), %r9       # k < nj?
    jge .P3_k_done
    
    movq %rbx, %rax
    imulq -40(%rbp), %rax     # i * nj
    addq %r9, %rax            # + k
    
    movq %r9, %rdx
    imulq -56(%rbp), %rdx     # k * nl
    addq %r8, %rdx            # + j
    
    movq -8(%rbp), %r10       # E pointer
    movsd (%r10,%rax,8), %xmm1
    
    movsd (%r12,%rdx,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r9
    jmp .P3_k_loop
    
.P3_k_done:
    movsd %xmm0, (%r15,%rcx,8)
    
    incq %r8
    jmp .P3_j_loop
    
.P3_i_next:
    incq %rbx
    jmp .P3_i_loop
    
.P3_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
