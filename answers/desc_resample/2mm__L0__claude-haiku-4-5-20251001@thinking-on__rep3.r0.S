.text
.globl mm2

mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load pointer arguments from stack
    movq 48(%rsp), %r10    # tmp
    movq 56(%rsp), %r11    # A
    movq 64(%rsp), %r12    # B
    movq 72(%rsp), %r13    # C
    movq 80(%rsp), %r14    # D
    
    # First loop: compute tmp = alpha * A * B
    xorq %r15, %r15       # i = 0
.L1i:
    cmpq %rdi, %r15
    jge .L1i_end
    
    xorq %rbx, %rbx       # j = 0
.L1j:
    cmpq %rsi, %rbx
    jge .L1j_end
    
    pxor %xmm2, %xmm2    # tmp[i*nj+j] = 0.0
    xorq %r8, %r8        # k = 0
.L1k:
    cmpq %rdx, %r8
    jge .L1k_end
    
    # Calculate indices
    movq %r15, %rax
    imulq %rdx, %rax      # rax = i * nk
    addq %r8, %rax        # rax = i * nk + k
    movsd (%r11, %rax, 8), %xmm3   # Load A[i*nk+k]
    
    movq %r8, %rax
    imulq %rsi, %rax      # rax = k * nj
    addq %rbx, %rax       # rax = k * nj + j
    movsd (%r12, %rax, 8), %xmm4   # Load B[k*nj+j]
    
    # tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm0, %xmm3    # alpha * A[i*nk+k]
    mulsd %xmm4, %xmm3    # * B[k*nj+j]
    addsd %xmm3, %xmm2
    
    incq %r8
    jmp .L1k
.L1k_end:
    
    # Store tmp[i * nj + j]
    movq %r15, %rax
    imulq %rsi, %rax      # rax = i * nj
    addq %rbx, %rax       # rax = i * nj + j
    movsd %xmm2, (%r10, %rax, 8)
    
    incq %rbx
    jmp .L1j
.L1j_end:
    
    incq %r15
    jmp .L1i
.L1i_end:
    
    # Second loop: D = beta * D + tmp * C
    xorq %r15, %r15      # i = 0
.L2i:
    cmpq %rdi, %r15
    jge .L2i_end
    
    xorq %rbx, %rbx      # j = 0
.L2j:
    cmpq %rcx, %rbx
    jge .L2j_end
    
    # Load D[i * nl + j]
    movq %r15, %rax
    imulq %rcx, %rax      # rax = i * nl
    addq %rbx, %rax       # rax = i * nl + j
    movsd (%r14, %rax, 8), %xmm2
    
    # Multiply by beta
    mulsd %xmm1, %xmm2
    
    # Add sum of tmp[i*nj+k] * C[k*nl+j] for k = 0..nj-1
    xorq %r8, %r8        # k = 0
.L2k:
    cmpq %rsi, %r8
    jge .L2k_end
    
    # Load tmp[i * nj + k]
    movq %r15, %rax
    imulq %rsi, %rax      # rax = i * nj
    addq %r8, %rax        # rax = i * nj + k
    movsd (%r10, %rax, 8), %xmm3
    
    # Load C[k * nl + j]
    movq %r8, %rax
    imulq %rcx, %rax      # rax = k * nl
    addq %rbx, %rax       # rax = k * nl + j
    movsd (%r13, %rax, 8), %xmm4
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r8
    jmp .L2k
.L2k_end:
    
    # Store D[i * nl + j]
    movq %r15, %rax
    imulq %rcx, %rax      # rax = i * nl
    addq %rbx, %rax       # rax = i * nl + j
    movsd %xmm2, (%r14, %rax, 8)
    
    incq %rbx
    jmp .L2j
.L2j_end:
    
    incq %r15
    jmp .L2i
.L2i_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
