    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Save alpha and beta
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13
    
    # rbx = m & -4 (vector loop bound)
    movq %rsi, %rbx
    andq $-4, %rbx
    
    # r12 = 8*m (row stride for A)
    leaq (%rsi,%rsi,8), %r12  # 9*m, wrong, fix below
    # Actually compute 8*m properly
    movq %rsi, %r12
    shlq $3, %r12
    
    # r13 = 8*n (row stride for C)
    movq %rdi, %r13
    shlq $3, %r13
    
    # r14 = C pointer (will advance)
    movq %rdx, %r14
    
    # i = 0
    xorl %edx, %edx
    
.Lrow_loop:
    cmpq %rdi, %rdx
    jge .Ldone
    
    # r8 = row i of A
    movq %rcx, %r8
    movq %rdx, %rax
    imulq %r12, %rax
    addq %rax, %r8
    
    # j = 0
    xorl %r11d, %r11d
    
.Lcol_loop:
    cmpq %rdx, %r11
    jg .Lnext_row
    
    # r10 = row j of A
    movq %rcx, %r10
    movq %r11, %rax
    imulq %r12, %rax
    addq %rax, %r10
    
    # Reset vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax  # k = 0
    
    # Vector loop if m >= 4
    cmpq %rbx, %rax
    jge .Lscalar_tail
    
.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm1
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop
    
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
.Lscalar_tail:
    cmpq %rsi, %rax
    jge .Lapply_beta
    
.Ltail_loop:
    vmovsd (%r8,%rax,8), %xmm1
    vmovsd (%r10,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rax
    cmpq %rsi, %rax
    jl .Ltail_loop
    
.Lapply_beta:
    # Compute C[i][j] address
    movq %r14, %rax
    movq %r11, %rcx
    imulq %r13, %rcx
    addq %rcx, %rax
    
    # C[i][j] = alpha * d + beta * C[i][j]
    vmovsd (%rax), %xmm1       # C[i][j]
    vmulsd %xmm13, %xmm1, %xmm1  # beta * C[i][j]
    vmulsd %xmm12, %xmm0, %xmm0  # alpha * d
    vaddsd %xmm0, %xmm1, %xmm0   # alpha*d + beta*C
    vmovsd %xmm0, (%rax)       # store back
    
    incq %r11
    jmp .Lcol_loop
    
.Lnext_row:
    addq %r13, %r14
    incq %rdx
    jmp .Lrow_loop
    
.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
