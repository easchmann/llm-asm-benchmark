.globl trmv
.align 16
trmv:
    test    rdi, rdi
    jle     .Lreturn
    
    xor     r8, r8
    
.Louter:
    cmp     r8, rdi
    jge     .Lreturn
    
    vxorpd  xmm0, xmm0, xmm0
    xor     r9, r9
    
    mov     rax, r8
    imul    rax, rdi
    lea     r10, [rsi + rax*8]
    
.Linner:
    cmp     r9, r8
    jg      .Lstore
    
    vmovsd  xmm1, [r10 + r9*8]
    vmovsd  xmm2, [rdx + r9*8]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    
    inc     r9
    jmp     .Linner
    
.Lstore:
    vmovsd  [rcx + r8*8], xmm0
    inc     r8
    jmp     .Louter
    
.Lreturn:
    ret
