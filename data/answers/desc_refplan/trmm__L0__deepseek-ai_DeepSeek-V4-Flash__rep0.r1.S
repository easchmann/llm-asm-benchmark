.text
.globl trmm
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # r12 = n & -4 (vector count)
    movq %rsi, %r12
    andq $-4, %r12
    
    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # r13 = i (row index)
    xorl %r13d, %r13d
    
.Louter:
    cmpq %rdi, %r13        # if i >= m, done
    jge .Ldone
    
    # r14 = &B[i][0] = rcx + 8*i*n
    movq %r13, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r14
    
    # k loop: r11 = i+1
    leaq 1(%r13), %r11
    
.Lkloop:
    cmpq %rdi, %r11        # if k >= m, break
    jge .Lscale
    
    # Broadcast A[k][i] into ymm2
    movq %r11, %rax        # k
    imulq %rdi, %rax       # k*m
    addq %r13, %rax        # k*m + i
    vbroadcastsd (%rdx,%rax,8), %ymm2
    
    # r10 = &B[k][0] = rcx + 8*k*n
    movq %r11, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r10
    
    # vector part: j = 0 to r12 step 4
    xorl %ebx, %ebx        # j = 0
    
.Lvloop:
    cmpq %r12, %rbx
    jge .Ltail
    
    vmovupd (%r14,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rbx,8)
    
    addq $4, %rbx
    jmp .Lvloop
    
.Ltail:
    # scalar tail
.Lsloop:
    cmpq %rsi, %rbx
    jge .Lnextk
    
    movsd (%r14,%rbx,8), %xmm1     # B[i][j]
    movsd (%r10,%rbx,8), %xmm3     # B[k][j]
    mulsd %xmm2, %xmm3             # A[k][i] * B[k][j]
    addsd %xmm3, %xmm1             # B[i][j] += ...
    movsd %xmm1, (%r14,%rbx,8)
    
    incq %rbx
    jmp .Lsloop
    
.Lnextk:
    incq %r11
    jmp .Lkloop
    
.Lscale:
    # scale row i by alpha (vector part)
    xorl %ebx, %ebx
    
.Lsvecloop:
    cmpq %r12, %rbx
    jge .Lstail
    
    vmovupd (%r14,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rbx,8)
    
    addq $4, %rbx
    jmp .Lsvecloop
    
.Lstail:
.Lssloop:
    cmpq %rsi, %rbx
    jge .Lnextrow
    
    movsd (%r14,%rbx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rbx,8)
    
    incq %rbx
    jmp .Lssloop
    
.Lnextrow:
    incq %r13
    jmp .Louter
    
.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
