    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save alpha and beta in callee-saved registers
    vmovapd %xmm0, %xmm14   # alpha
    vmovapd %xmm1, %xmm15   # beta
    
    # rbx = m & -4 (vector loop bound)
    movq %rsi, %rbx
    andq $-4, %rbx
    
    # r12 = 8*m (row stride for A)
    movq %rsi, %r12
    shlq $3, %r12
    
    # r13 = 8*n (row stride for C)
    movq %rdi, %r13
    shlq $3, %r13
    
    # r14 = C pointer (will advance)
    movq %rdx, %r14
    
    # r15 = A pointer (preserved)
    movq %rcx, %r15
    
    # i = 0, use ecx as loop counter (already saved)
    xorl %edx, %edx
    
.Lrow_loop:
    cmpq %rdi, %rdx
    jge .Ldone
    
    # Compute row i of A: A + i*8*m
    movq %r15, %r8
    movq %rdx, %rax
    imulq %r12, %rax
    addq %rax, %r8
    
    # j = 0
    xorl %r11d, %r11d
    
.Lcol_loop:
    cmpq %rdx, %r11
    jg .Lnext_row
    
    # Compute row j of A: A + j*8*m
    movq %r15, %r10
    movq %r11, %rax
    imulq %r12, %rax
    addq %rax, %r10
    
    # Reset scalar accumulator in xmm0 (use it for dot product)
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %eax, %eax  # k = 0
    
    # Vector loop if m >= 4
    cmpq %rbx, %rax
    jge .Lscalar_tail
    
    # Use ymm1 for vector accumulator
    vxorpd %ymm1, %ymm1, %ymm1
    
.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm2
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop
    
    # Reduce ymm1 to scalar in xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
.Lscalar_tail:
    cmpq %rsi, %rax
    jge .Lapply_beta
    
.Ltail_loop:
    vmovsd (%r8,%rax,8), %xmm2
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rax
    cmpq %rsi, %rax
    jl .Ltail_loop
    
.Lapply_beta:
    # Compute C[i][j] address: C + i*8*n + j*8
    movq %r14, %rax           # C + i*8*n (r14 already advanced)
    movq %r11, %rcx
    shlq $3, %rcx             # j*8
    addq %rcx, %rax
    
    # C[i][j] = alpha * d + beta * C[i][j]
    vmovsd (%rax), %xmm2       # C[i][j]
    vmulsd %xmm15, %xmm2, %xmm2  # beta * C[i][j]
    vmulsd %xmm14, %xmm0, %xmm0  # alpha * d
    vaddsd %xmm0, %xmm2, %xmm0   # alpha*d + beta*C
    vmovsd %xmm0, (%rax)       # store back
    
    incq %r11
    jmp .Lcol_loop
    
.Lnext_row:
    addq %r13, %r14
    incq %rdx
    jmp .Lrow_loop
    
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
