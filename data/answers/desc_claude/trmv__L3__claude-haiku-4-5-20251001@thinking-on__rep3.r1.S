.globl trmv
.align 16
trmv:
    testq   %rdi, %rdi
    jle     .Lreturn
    
    xorq    %r8, %r8
    
.Louter:
    cmpq    %rdi, %r8
    jge     .Lreturn
    
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9
    
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi, %rax, 8), %r10
    
.Linner:
    cmpq    %r8, %r9
    jg      .Lstore
    
    vmovsd  (%r10, %r9, 8), %xmm1
    vmovsd  (%rdx, %r9, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    incq    %r9
    jmp     .Linner
    
.Lstore:
    vmovsd  %xmm0, (%rcx, %r8, 8)
    incq    %r8
    jmp     .Louter
    
.Lreturn:
    ret
