.globl syrk
.text
syrk:
    pushq %rbx
    vzeroupper
    
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta
    
    movq %rsi, %rbx          # rbx = m
    andq $-4, %rbx           # rbx = m & ~3
    
    movq %rdx, %r9           # r9 = C row pointer
    movq %rcx, %r8           # r8 = A row i pointer
    
    xorl %edx, %edx          # i = 0
    
.Lrow_i:
    cmpq %rdi, %rdx
    jge .Ldone
    
    xorl %r11d, %r11d        # j = 0
    movq %rcx, %r10          # r10 = A row j pointer (start of A)
    
.Lcol_j:
    cmpq %rdx, %r11
    jg .Lnext_i
    
    # compute dot product
    vxorpd %ymm2, %ymm2, %ymm2
    
    # vector part: k from 0 to rbx, step 4
    xorl %eax, %eax          # k = 0
    
.Lvec:
    cmpq %rbx, %rax
    jae .Lvec_end
    
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    jmp .Lvec
    
.Lvec_end:
    # reduce ymm2 to scalar: sum all 4 double-precision lanes
    vhaddpd %ymm2, %ymm2, %ymm2    # [a+b, c+d] in lower 128 bits, [e+f, g+h] in upper
    vextractf128 $1, %ymm2, %xmm3  # get upper 128 bits
    vaddpd %xmm3, %xmm2, %xmm2     # add upper to lower: result in lower 64 bits
    
    # scalar tail: from rax to m
.Lscalar:
    cmpq %rsi, %rax
    jge .Ldone_dot
    
    movsd (%r8,%rax,8), %xmm3
    mulsd (%r10,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    incq %rax
    jmp .Lscalar
    
.Ldone_dot:
    # C[i][j] = beta * C[i][j] + alpha * dot
    movsd (%r9,%r11,8), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9,%r11,8)
    
    incq %r11
    addq %rsi, %r10          # move to next row of A
    jmp .Lcol_j
    
.Lnext_i:
    incq %rdx
    addq %rsi, %r8
    addq %rdi, %r9
    jmp .Lrow_i
    
.Ldone:
    vzeroupper
    popq %rbx
    ret
