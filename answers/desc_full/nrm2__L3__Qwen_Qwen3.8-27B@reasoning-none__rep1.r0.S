    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    
    movq    %rdi, %r13
    movq    %rsi, %r12
    
    cmpq    $1, %r13
    je      .L_n1
    
    vzeroupper
    vxorpd  %ymm0, %ymm0, %ymm0
    
    movq    %r13, %r14
    
    cmpq    $4, %r14
    jb      .L_scalar
    
.L_vec:
    vmovupd %ymm1, (%r12)
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r12
    subq    $4, %r14
    cmpq    $4, %r14
    jge     .L_vec
    
    # ymm0 = [a0, a1, a2, a3] = sum of squares of first (n%4==0 ? n : n-4*k) elements
    # Combine 4 lanes to scalar
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [a2, a3]
    vaddpd  %xmm0, %xmm1, %xmm1      # xmm1 = [a0+a2, a1+a3]
    movhlps %xmm1, %xmm2             # xmm2 = [a1+a3, a1+a3]
    vaddsd  %xmm1, %xmm2, %xmm2      # xmm2 = (a0+a2) + (a1+a3) = total of vector part
    
    # Now process remaining scalars into xmm2
.L_scalar:
    testq   %r14, %r14
    jle     .L_sqrt
    
    vmovsd  %xmm3, (%r12)
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r12
    decq    %r14
    jmp     .L_scalar
    
.L_sqrt:
    vsqrtsd %xmm2, %xmm2, %xmm0
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
.L_n1:
    vzeroupper
    vmovsd  %xmm0, (%r12)
    vmulsd  %xmm0, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
    .size nrm2, .-nrm2
