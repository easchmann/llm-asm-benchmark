# trmv: y = L * x (lower-triangular matrix-vector multiply)
# void trmv(long n, const double *L, const double *x, double *y)
# RDI = n, RSI = L, RDX = x, RCX = y
# System V AMD64 calling convention

    .text
    .globl trmv
    .type trmv, @function

trmv:
    push    %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = L pointer
    movq    %rdx, %r10         # r10 = x pointer
    movq    %rcx, %r11         # r11 = y pointer
    
    # Use scalar loop for correctness
    xorq    %r12, %r12         # i = 0
    
.Louter_loop:
    cmpq    %r8, %r12          # i < n?
    jge     .Ldone
    
    # y[i] = 0.0
    xorpd   %xmm0, %xmm0
    
    # Compute i*n
    movq    %r12, %rbx
    imulq   %r8, %rbx          # rbx = i*n
    
    xorq    %r14, %r14         # j = 0
    
.Linner_loop:
    cmpq    %r12, %r14         # j <= i?
    jg      .Lstore_y
    
    # Load L[i*n + j]
    movq    %rbx, %rax
    addq    %r14, %rax         # rax = i*n + j
    movsd   (%r9,%rax,8), %xmm1
    
    # Load x[j]
    movsd   (%r10,%r14,8), %xmm2
    
    # y[i] += L[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r14
    jmp     .Linner_loop
    
.Lstore_y:
    # Store y[i]
    movsd   %xmm0, (%r11,%r12,8)
    
    incq    %r12
    jmp     .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
.size trmv, .-trmv
