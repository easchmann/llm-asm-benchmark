.globl gesummv
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    test %rdi, %rdi
    jle .Ldone
    
    mov %rdi, %r12  # r12 = n
    xor %rax, %rax  # rax = i (outer loop counter)
    
.Louter:
    cmp %rax, %r12
    jge .Ldone
    
    xorpd %xmm2, %xmm2  # tmp_accum = 0.0
    xorpd %xmm3, %xmm3  # y_accum = 0.0
    
    xor %rbx, %rbx  # rbx = j (inner loop counter)
    
.Linner:
    cmp %rbx, %r12
    jge .Linner_done
    
    # Calculate index: i*n + j
    mov %rax, %r10
    imul %r12, %r10  # r10 = i*n
    add %rbx, %r10   # r10 = i*n+j
    
    # tmp[i] += A[i*n+j] * x[j]
    movsd (%rsi,%r10,8), %xmm4  # xmm4 = A[i*n+j]
    movsd (%r8,%rbx,8), %xmm5   # xmm5 = x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    # y[i] += B[i*n+j] * x[j]
    movsd (%rdx,%r10,8), %xmm4  # xmm4 = B[i*n+j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rbx
    jmp .Linner
    
.Linner_done:
    # Store tmp[i]
    movsd %xmm2, (%rcx,%rax,8)
    
    # y[i] = alpha * tmp[i] + beta * y[i]
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4  # xmm4 = alpha * tmp[i]
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5  # xmm5 = beta * y[i]
    addsd %xmm5, %xmm4
    
    # Store y[i]
    movsd %xmm4, (%r9,%rax,8)
    
    inc %rax
    jmp .Louter
    
.Ldone:
    ret
