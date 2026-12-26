    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Set up frame
    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r12          # r12 = L
    movq    %rdx, %r13          # r13 = x
    movq    %rcx, %r14          # r14 = y
    
    testq   %r15, %r15
    jle     .Ldone              # if n <= 0, return
    
    xorl    %ebx, %ebx          # i = 0 (main loop counter)
    
.Louter_loop:
    # Zero the accumulator for y[i]
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r14,%rbx,8)   # y[i] = 0.0
    
    # Compute row pointer: L + i*n
    movq    %r15, %rax          # rax = n
    imulq   %rbx, %rax          # rax = i*n
    leaq    (%r12,%rax,8), %r8  # r8 = &L[i*n]
    
    # Initialize loop for j
    xorl    %ecx, %ecx          # j = 0
    testq   %rbx, %rbx
    jz      .Ldone_row          # if i == 0, skip inner loop (only j=0)
    
.Linner_loop:
    # Load L[i*n + j] and x[j]
    movsd   (%r8,%rcx,8), %xmm1    # xmm1 = L[i*n + j]
    movsd   (%r13,%rcx,8), %xmm2   # xmm2 = x[j]
    mulsd   %xmm2, %xmm1           # xmm1 = L[i*n + j] * x[j]
    addsd   %xmm1, %xmm0           # y[i] += product
    
    incq    %rcx
    cmpq    %rbx, %rcx
    jle     .Linner_loop
    
.Ldone_row:
    # Store the accumulated y[i]
    movsd   %xmm0, (%r14,%rbx,8)
    
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
    .size   trmv, .-trmv
