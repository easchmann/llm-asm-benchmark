    .text
    .globl trmv
    .type trmv, @function
    .p2align 4

trmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = L base pointer
    movq    %rdx, %r14          # r14 = x base pointer
    movq    %rcx, %r15          # r15 = y base pointer

    testq   %r12, %r12
    jle     .Ldone

    xorq    %rax, %rax          # rax = i = 0

.Lrow_loop:
    # i = rax
    # rbp = &L[i*n]
    movq    %r12, %rbx
    imulq   %rax, %rbx          # rbx = i * n
    leaq    (,%rbx, 8), %r13    # No! r13 is L base. Use rbp.
    
    # Compute &L[i*n] into rbp
    # rbp = r13 + i*n*8
    movq    %r12, %rbx
    imulq   %rax, %rbx
    shll    $3, %eax             # No, this modifies rax
    
    # Let me use: rbp = r13 + (rax * r12 * 8)
    # Compute rax * r12 first
    movq    %rax, %rbx
    imulq   %r12, %rbx          # rbx = i * n
    leaq    (%r13, %rbx, 8), %rbp  # rbp = &L[i][0]
    
    # Initialize sum = 0
    xorpd   %xmm0, %xmm0
    
    # j from 0 to i (inclusive)
    xorq    %rcx, %rcx          # rcx = j = 0
    
.Lcol_loop:
    # sum += L[i][j] * x[j]
    # L[i][j] is at rbp + j*8
    # x[j] is at r14 + j*8
    vmulsd  (%r14, %rcx, 8), (%rbp, %rcx, 8)
    # Wait, vmulsd src1, src2 -> dst. Let me check: vmulsd m, xmm, xmm
    # Actually: vmulsd src1, src2, dst where dst = src2 * src1
    # I want: xmm0 += L[i][j] * x[j]
    # So: tmp = L[i][j] * x[j], then xmm0 += tmp
    
    vmovsd  (%rbp, %rcx, 8), %xmm1    # xmm1 = L[i][j]
    vmulsd  (%r14, %rcx, 8), %xmm1    # xmm1 = L[i][j] * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0 += xmm1
    
    incq    %rcx
    cmpq    %rax, %rcx
    jle     .Lcol_loop
    
    # Store result: y[i] = xmm0
    vmovsd  %xmm0, (%r15, %rax, 8)
    
    # Next row
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
