.globl gemm

gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    
    xorq %r12, %r12         # i = 0
.Li:
    cmpq %rdi, %r12         # if (i >= ni)
    jge .Ldone
    
    xorq %r13, %r13         # j = 0
.Lj:
    cmpq %rsi, %r13         # if (j >= nj)
    jge .Lnext_i
    
    movq %r12, %rax         # rax = i
    imulq %rsi, %rax        # rax = i * nj
    addq %r13, %rax         # rax = i * nj + j
    
    movsd (%rcx,%rax,8), %xmm2   # xmm2 = C[i*nj+j]
    mulsd %xmm1, %xmm2          # xmm2 *= beta
    
    xorq %r14, %r14         # k = 0
.Lk:
    cmpq %rdx, %r14         # if (k >= nk)
    jge .Lend_inner
    
    movq %r12, %r10         # r10 = i
    imulq %rdx, %r10        # r10 = i * nk
    addq %r14, %r10         # r10 = i * nk + k
    movsd (%r8,%r10,8), %xmm3    # xmm3 = A[i*nk+k]
    
    movq %r14, %r11         # r11 = k
    imulq %rsi, %r11        # r11 = k * nj
    addq %r13, %r11         # r11 = k * nj + j
    movsd (%r9,%r11,8), %xmm4    # xmm4 = B[k*nj+j]
    
    mulsd %xmm4, %xmm3      # xmm3 *= xmm4
    mulsd %xmm0, %xmm3      # xmm3 *= alpha
    addsd %xmm3, %xmm2      # xmm2 += xmm3
    
    incq %r14               # k++
    jmp .Lk
    
.Lend_inner:
    movq %r12, %rax         # rax = i
    imulq %rsi, %rax        # rax = i * nj
    addq %r13, %rax         # rax = i * nj + j
    
    movsd %xmm2, (%rcx,%rax,8)   # C[i*nj+j] = xmm2
    
    incq %r13               # j++
    jmp .Lj
    
.Lnext_i:
    incq %r12               # i++
    jmp .Li
    
.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
