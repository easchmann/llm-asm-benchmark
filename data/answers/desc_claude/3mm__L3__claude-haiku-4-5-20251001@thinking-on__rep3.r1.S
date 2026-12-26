.globl mm3
.text

mm3:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp
    
    # Save parameters on stack
    movq %rdi, 0(%rsp)     # ni
    movq %rsi, 8(%rsp)     # nj
    movq %rdx, 16(%rsp)    # nk
    movq %rcx, 24(%rsp)    # nl
    movq %r8, 32(%rsp)     # nm
    movq %r9, 40(%rsp)     # E
    
    # Load array pointers from stack
    movq 96(%rsp), %r10    # A
    movq 104(%rsp), %r11   # B
    movq 112(%rsp), %r12   # F
    movq 120(%rsp), %r13   # C
    movq 128(%rsp), %r14   # D
    movq 136(%rsp), %r15   # G
    
    # Phase 1: E = A * B (ni x nk * nk x nj -> ni x nj)
    xorq %rax, %rax        # i = 0
loop1_i:
    cmpq 0(%rsp), %rax     # i < ni?
    jge done1_i
    
    xorq %rbx, %rbx        # j = 0
loop1_j:
    cmpq 8(%rsp), %rbx     # j < nj?
    jge done1_j
    
    pxor %xmm0, %xmm0      # accumulator = 0.0
    xorq %rcx, %rcx        # k = 0
loop1_k:
    cmpq 16(%rsp), %rcx    # k < nk?
    jge done1_k
    
    movq %rax, %rdx        # rdx = i
    imulq 16(%rsp), %rdx   # rdx *= nk
    addq %rcx, %rdx        # rdx += k
    movsd (%r10, %rdx, 8), %xmm1    # xmm1 = A[i*nk+k]
    
    movq %rcx, %rsi        # rsi = k
    imulq 8(%rsp), %rsi    # rsi *= nj
    addq %rbx, %rsi        # rsi += j
    movsd (%r11, %rsi, 8), %xmm2    # xmm2 = B[k*nj+j]
    
    mulsd %xmm2, %xmm1     # xmm1 *= xmm2
    addsd %xmm1, %xmm0     # accumulate
    
    incq %rcx
    jmp loop1_k
done1_k:
    
    movq %rax, %rdx        # rdx = i
    imulq 8(%rsp), %rdx    # rdx *= nj
    addq %rbx, %rdx        # rdx += j
    movsd %xmm0, 40(%rsp, %rdx, 8)  # E[i*nj+j] = accumulator
    
    incq %rbx
    jmp loop1_j
done1_j:
    
    incq %rax
    jmp loop1_i
done1_i:
    
    # Phase 2: F = C * D (nj x nm * nm x nl -> nj x nl)
    xorq %rax, %rax        # i = 0
loop2_i:
    cmpq 8(%rsp), %rax     # i < nj?
    jge done2_i
    
    xorq %rbx, %rbx        # j = 0
loop2_j:
    cmpq 24(%rsp), %rbx    # j < nl?
    jge done2_j
    
    pxor %xmm0, %xmm0      # accumulator = 0.0
    xorq %rcx, %rcx        # k = 0
loop2_k:
    cmpq 32(%rsp), %rcx    # k < nm?
    jge done2_k
    
    movq %rax, %rdx        # rdx = i
    imulq 32(%rsp), %rdx   # rdx *= nm
    addq %rcx, %rdx        # rdx += k
    movsd (%r13, %rdx, 8), %xmm1    # xmm1 = C[i*nm+k]
    
    movq %rcx, %rsi        # rsi = k
    imulq 24(%rsp), %rsi   # rsi *= nl
    addq %rbx, %rsi        # rsi += j
    movsd (%r14, %rsi, 8), %xmm2    # xmm2 = D[k*nl+j]
    
    mulsd %xmm2, %xmm1     # xmm1 *= xmm2
    addsd %xmm1, %xmm0     # accumulate
    
    incq %rcx
    jmp loop2_k
done2_k:
    
    movq %rax, %rdx        # rdx = i
    imulq 24(%rsp), %rdx   # rdx *= nl
    addq %rbx, %rdx        # rdx += j
    movsd %xmm0, (%r12, %rdx, 8)    # F[i*nl+j] = accumulator
    
    incq %rbx
    jmp loop2_j
done2_j:
    
    incq %rax
    jmp loop2_i
done2_i:
    
    # Phase 3: G = E * F (ni x nj * nj x nl -> ni x nl)
    xorq %rax, %rax        # i = 0
loop3_i:
    cmpq 0(%rsp), %rax     # i < ni?
    jge done3_i
    
    xorq %rbx, %rbx        # j = 0
loop3_j:
    cmpq 24(%rsp), %rbx    # j < nl?
    jge done3_j
    
    pxor %xmm0, %xmm0      # accumulator = 0.0
    xorq %rcx, %rcx        # k = 0
loop3_k:
    cmpq 8(%rsp), %rcx     # k < nj?
    jge done3_k
    
    movq %rax, %rdx        # rdx = i
    imulq 8(%rsp), %rdx    # rdx *= nj
    addq %rcx, %rdx        # rdx += k
    movsd 40(%rsp, %rdx, 8), %xmm1  # xmm1 = E[i*nj+k]
    
    movq %rcx, %rsi        # rsi = k
    imulq 24(%rsp), %rsi   # rsi *= nl
    addq %rbx, %rsi        # rsi += j
    movsd (%r12, %rsi, 8), %xmm2    # xmm2 = F[k*nl+j]
    
    mulsd %xmm2, %xmm1     # xmm1 *= xmm2
    addsd %xmm1, %xmm0     # accumulate
    
    incq %rcx
    jmp loop3_k
done3_k:
    
    movq %rax, %rdx        # rdx = i
    imulq 24(%rsp), %rdx   # rdx *= nl
    addq %rbx, %rdx        # rdx += j
    movsd %xmm0, (%r15, %rdx, 8)    # G[i*nl+j] = accumulator
    
    incq %rbx
    jmp loop3_j
done3_j:
    
    incq %rax
    jmp loop3_i
done3_i:
    
    # Cleanup and return
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq
