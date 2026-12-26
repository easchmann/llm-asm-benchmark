.globl mvt
mvt:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (long)
    # %rsi = x1 (double *)
    # %rdx = x2 (double *)
    # %rcx = y_1 (const double *)
    # %r8 = y_2 (const double *)
    # %r9 = A (const double *)
    
    testq %rdi, %rdi
    jz .done
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xorl %r10d, %r10d      # i = 0
.L1i:
    cmpq %rdi, %r10        # compare i with n
    jge .L1i_end
    
    # Load x1[i]
    movq %r10, %rax
    imulq $8, %rax
    movsd (%rsi,%rax), %xmm0
    
    # j loop
    xorl %r11d, %r11d      # j = 0
.L1j:
    cmpq %rdi, %r11        # compare j with n
    jge .L1j_end
    
    # Compute offset for A[i*n + j]
    movq %r10, %rax
    imulq %rdi, %rax       # rax = i * n
    addq %r11, %rax        # rax = i * n + j
    imulq $8, %rax         # rax = (i * n + j) * 8
    
    # Load A[i*n + j] and y_1[j], multiply, add to x1[i]
    movsd (%r9,%rax), %xmm1       # A[i*n + j]
    movq %r11, %rax
    imulq $8, %rax                # j * 8
    movsd (%rcx,%rax), %xmm2      # y_1[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .L1j
    
.L1j_end:
    # Store x1[i]
    movq %r10, %rax
    imulq $8, %rax
    movsd %xmm0, (%rsi,%rax)
    
    incq %r10
    jmp .L1i
    
.L1i_end:
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xorl %r10d, %r10d      # i = 0
.L2i:
    cmpq %rdi, %r10        # compare i with n
    jge .L2i_end
    
    # Load x2[i]
    movq %r10, %rax
    imulq $8, %rax
    movsd (%rdx,%rax), %xmm0
    
    # j loop
    xorl %r11d, %r11d      # j = 0
.L2j:
    cmpq %rdi, %r11        # compare j with n
    jge .L2j_end
    
    # Compute offset for A[j*n + i]
    movq %r11, %rax
    imulq %rdi, %rax       # rax = j * n
    addq %r10, %rax        # rax = j * n + i
    imulq $8, %rax         # rax = (j * n + i) * 8
    
    # Load A[j*n + i] and y_2[j], multiply, add to x2[i]
    movsd (%r9,%rax), %xmm1       # A[j*n + i]
    movq %r11, %rax
    imulq $8, %rax                # j * 8
    movsd (%r8,%rax), %xmm2       # y_2[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .L2j
    
.L2j_end:
    # Store x2[i]
    movq %r10, %rax
    imulq $8, %rax
    movsd %xmm0, (%rdx,%rax)
    
    incq %r10
    jmp .L2i
    
.L2i_end:
.done:
    ret
