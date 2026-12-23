.globl mvt

mvt:
    # Arguments (System V x86-64 ABI):
    # rdi = n
    # rsi = x1 (pointer)
    # rdx = x2 (pointer)
    # rcx = y_1 (pointer)
    # r8  = y_2 (pointer)
    # r9  = A (pointer)
    
    # First part: x1 = x1 + A * y_1
    # For each row i of A: x1[i] += dot(A[i*n..], y_1)
    xorq %r10, %r10        # i = 0
    
.loop_x1:
    cmpq %r10, %rdi        # if (i >= n) exit
    jge .done_x1
    
    xorpd %xmm0, %xmm0    # acc = 0.0
    xorq %r11, %r11        # j = 0
    
.inner_x1:
    cmpq %r11, %rdi        # if (j >= n) exit inner
    jge .done_inner_x1
    
    # Compute index: i*n + j
    movq %r10, %rax        # rax = i
    imulq %rdi, %rax       # rax = i * n
    addq %r11, %rax        # rax = i * n + j
    
    # Load A[i*n + j]
    movsd (%r9, %rax, 8), %xmm1   # xmm1 = A[i*n + j]
    
    # Load y_1[j]
    movsd (%rcx, %r11, 8), %xmm2   # xmm2 = y_1[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .inner_x1
    
.done_inner_x1:
    # x1[i] += acc
    movsd (%rsi, %r10, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %r10, 8)
    
    incq %r10
    jmp .loop_x1
    
.done_x1:
    # Second part: x2 = x2 + A^T * y_2
    # For each column j of A: x2[j] += dot(A[*n+j], y_2)
    xorq %r10, %r10        # j = 0
    
.loop_x2:
    cmpq %r10, %rdi        # if (j >= n) exit
    jge .done_x2
    
    xorpd %xmm0, %xmm0    # acc = 0.0
    xorq %r11, %r11        # i = 0
    
.inner_x2:
    cmpq %r11, %rdi        # if (i >= n) exit inner
    jge .done_inner_x2
    
    # Compute index: i*n + j
    movq %r11, %rax        # rax = i
    imulq %rdi, %rax       # rax = i * n
    addq %r10, %rax        # rax = i * n + j
    
    # Load A[i*n + j]
    movsd (%r9, %rax, 8), %xmm1    # xmm1 = A[i*n + j]
    
    # Load y_2[i]
    movsd (%r8, %r11, 8), %xmm2    # xmm2 = y_2[i]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .inner_x2
    
.done_inner_x2:
    # x2[j] += acc
    movsd (%rdx, %r10, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %r10, 8)
    
    incq %r10
    jmp .loop_x2
    
.done_x2:
    ret
