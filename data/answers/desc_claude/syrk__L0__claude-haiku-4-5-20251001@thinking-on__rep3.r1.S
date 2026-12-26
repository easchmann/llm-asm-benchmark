.globl syrk

syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = m (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = C (double*)
    # rcx = A (double*)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    # Preserve pointer arguments in callee-saved registers
    movq %rdx, %r12        # r12 = C
    movq %rcx, %r13        # r13 = A
    
    # i loop: for i = 0 to n-1
    xorq %r8, %r8          # i = 0
    
.outer_loop:
    cmpq %rdi, %r8         # if i >= n
    jge .done
    
    # Cache i*n
    movq %r8, %r9
    imulq %rdi, %r9        # r9 = i*n
    
    # Beta loop: multiply C[i*n + 0..i] by beta
    # for j = 0 to i
    xorq %r10, %r10        # j = 0
    
.beta_loop:
    cmpq %r8, %r10         # if j > i
    jg .beta_loop_done
    
    # C[i*n + j] *= beta
    movq %r9, %r11
    addq %r10, %r11        # r11 = i*n + j
    movsd (%r12, %r11, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r12, %r11, 8)
    
    incq %r10
    jmp .beta_loop
    
.beta_loop_done:
    
    # K loop: for k = 0 to m-1
    xorq %r11, %r11        # k = 0
    
.k_loop:
    cmpq %rsi, %r11        # if k >= m
    jge .k_loop_done
    
    # Load A[i*m + k]
    movq %r8, %rax
    imulq %rsi, %rax       # rax = i*m
    movq %rax, %rcx
    addq %r11, %rcx        # rcx = i*m + k
    movsd (%r13, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2    # xmm2 = alpha * A[i*m + k]
    
    # J loop: for j = 0 to i
    xorq %r10, %r10        # j = 0
    
.j_loop:
    cmpq %r8, %r10         # if j > i
    jg .j_loop_done
    
    # Load A[j*m + k]
    movq %r10, %rcx
    imulq %rsi, %rcx       # rcx = j*m
    addq %r11, %rcx        # rcx = j*m + k
    movsd (%r13, %rcx, 8), %xmm3
    
    # Update C[i*n + j]
    movq %r9, %rcx
    addq %r10, %rcx        # rcx = i*n + j
    movsd (%r12, %rcx, 8), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r12, %rcx, 8)
    
    incq %r10
    jmp .j_loop
    
.j_loop_done:
    incq %r11
    jmp .k_loop
    
.k_loop_done:
    incq %r8
    jmp .outer_loop
    
.done:
    popq %r13
    popq %r12
    ret
