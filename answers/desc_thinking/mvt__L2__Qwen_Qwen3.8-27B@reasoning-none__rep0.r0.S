.text
.globl mvt

mvt:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx      # %rbx = n
    movq %rsi, %r12      # %r12 = x1
    movq %rdx, %r13      # %r13 = x2
    movq %rcx, %r14      # %r14 = y_1
    movq %r8,  %r15      # %r15 = y_2
    # %r9 = A

    testq %rbx, %rbx
    jle .mvt_done

    movq $0, %rax        # i = 0

.mvt_outer:
    # i is in %rax
    # Compute row_i_start = i * n * 8 (byte offset for A[i,:])
    movq %rax, %r11
    imulq %rbx, %r11     # r11 = i * n (element offset)
    leaq (%r9,%r11,8), %r11   # r11 = &A[i*n] = start of row i in A

    # Accumulators
    xorps %xmm0, %xmm0   # sum_x1
    xorps %xmm1, %xmm1   # sum_x2

    movq $0, %r12        # j = 0 (reusing r12, x1 is in r12... wait)
    # Oops, r12 is x1. Let me use a different register.
    # Let me use %rcx for j? No, rcx is y_1. 
    # Let me save more or use stack.
    
    # Actually, let me just reassign. I have r12=x1, r13=x2, r14=y_1, r15=y_2, rbx=n, r9=A, rax=i
    # I need a register for j. Let me use %rcx by saving/restoring, or use %r8? No, r8 is y_2 originally but I moved it to r15.
    # So %r8 is free. Let me use %r8 for j.

    movq $0, %r8         # j = 0

.mvt_inner:
    # j is in %r8
    # For x1: A[i][j] * y_1[j]
    # &A[i*n + j] = r11 + j*8
    # &y_1[j] = r14 + j*8
    
    leaq (%r11,%r8,8), %rcx
    movsd (%rcx), %xmm2
    
    leaq (%r14,%r8,8), %rcx
    movsd (%rcx), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0

    # For x2: A[j][i] * y_2[j]
    # &A[j*n + i] = A + j*n + i (element offset)
    # = r9 + (j*n + i)*8
    
    movq %r8, %rcx
    imulq %rbx, %rcx
    addq %rax, %rcx
    leaq (%r9,%rcx,8), %rcx
    movsd (%rcx), %xmm4
    
    leaq (%r15,%r8,8), %rcx
    movsd (%rcx), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm1

    incq %r8
    cmpq %rbx, %r8
    jl .mvt_inner

    # x1[i] += xmm0
    leaq (%r12,%rax,8), %rcx
    movsd (%rcx), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rcx)

    # x2[i] += xmm1
    leaq (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx)

    incq %rax
    cmpq %rbx, %rax
    jl .mvt_outer

.mvt_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
