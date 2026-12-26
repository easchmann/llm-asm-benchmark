    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B
    
    # alpha is in %xmm0, save it
    movsd   %xmm0, -8(%rsp)
    
    movq    $0, %rbx          # i = 0

.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone
    
    movq    $0, %r10          # c = 0
    
.Lc_loop:
    cmpq    %r13, %r10
    jge     .Lc_done
    
    # Load B[i, c] into xmm0
    # B index = i*n + c
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovsd  (%rax), %xmm0
    
    # j = i+1
    leaq    1(%rbx), %r8
    
.Lj_loop:
    cmpq    %r12, %r8
    jge     .Lj_done
    
    # Load A[j,i] into xmm1
    # A index = j*m + i
    movq    %r12, %rax
    imulq   %r8, %rax
    addq    %rbx, %rax
    addq    %r14, %rax
    vmovsd  (%rax), %xmm1
    
    # Load B[j, c] into xmm2
    movq    %r13, %rax
    imulq   %r8, %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovsd  (%rax), %xmm2
    
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    
    incq    %r8
    jmp     .Lj_loop
    
.Lj_done:
    # Multiply by alpha
    movsd   -8(%rsp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    
    # Store back to B[i, c]
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovsd  %xmm0, (%rax)
    
    incq    %r10
    
    jmp     .Lc_loop
    
.Lc_done:
    incq    %rbx
    jmp     .Li_loop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    ret
    .size trmm, .-trmm
