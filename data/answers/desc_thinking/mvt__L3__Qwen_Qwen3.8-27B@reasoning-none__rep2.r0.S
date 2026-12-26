    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V AMD64 ABI:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq  %rdi, %r12      # r12 = n
    movq  %rsi, %r13      # r13 = x1
    movq  %rdx, %r14      # r14 = x2
    movq  %rcx, %r15      # r15 = y_1
    movq  %r8,  %r11      # r11 = y_2
    movq  %r9,  %r10      # r10 = A
    
    cmpq  $0, %r12
    je    .L_done
    
    xorq  %rbx, %rbx      # i = 0
    
.L_outer:
    # i = rbx
    # Compute i * 8 for x1[i] and x2[i]
    leaq  (%r13, %rbx, 8), %rax   # &x1[i]
    leaq  (%r14, %rbx, 8), %rcx   # &x2[i]
    
    movsd (%rax), %xmm0            # xmm0 = x1[i]
    movsd (%rcx), %xmm1            # xmm1 = x2[i]
    
    # Compute row pointer for A[i, *]: A + i*n*8
    movq  %r12, %rax
    imulq %rbx, %rax               # rax = i * n
    leaq  (%r10, %rax, 8), %r8     # r8 = &A[i, 0]
    
    xorq  %rcx, %rcx              # j = 0  -- but we just used rcx for &x2[i]! Conflict.
    
.L_inner:
    # j = rcx
    # Load A[i, j] at r8 + j*8
    leaq  (%r8, %rcx, 8), %rax     # &A[i, j]
    movsd (%rax), %xmm2
    
    # Load y_1[j] at r15 + j*8
    leaq  (%r15, %rcx, 8), %rax
    movsd (%rax), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0             # xmm0 += A[i,j] * y_1[j]
    
    # Load A[j, i] = A[j*n + i]
    # A[j, i] is at A + (j*n + i) * 8
    movq  %r12, %rax
    imulq %rcx, %rax               # rax = j * n
    addq  %rbx, %rax               # rax = j * n + i
    leaq  (%r10, %rax, 8), %rax    # &A[j, i]
    movsd (%rax), %xmm4
    
    # Load y_2[j] at r11 + j*8
    leaq  (%r11, %rcx, 8), %rax
    movsd (%rax), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm1             # xmm1 += A[j,i] * y_2[j]
    
    incq  %rcx
    cmpq  %r12, %rcx
    jl    .L_inner
    
    # Store results
    # Recompute &x1[i] and &x2[i] since we clobbered those registers
    leaq  (%r13, %rbx, 8), %rax
    movsd %xmm0, (%rax)
    leaq  (%r14, %rbx, 8), %rax
    movsd %xmm1, (%rax)
    
    incq  %rbx
    cmpq  %r12, %rbx
    jl    .L_outer
    
.L_done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
    
    .size mvt, .-mvt
