    .section .rodata
    .align 32
c0125:
        .long 0x3F800000          # 0.125 as double (32-bit pattern, but we need double)
        # Actually 0.125 = 2^-3, as double: 0x3F80000000000000
        # Let me fix: use .quad
    # Remove the above, redo properly below.

    .text
    .globl heat3d
    .type heat3d, @function

# Re-do the rodata correctly
    .section .rodata
    .align 32
c0125:
        .quad 0x3F80000000000000  # 0.125 as IEEE 754 double

    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rsi, %r15            # r15 = n
    movq    %rdi, %r14
    shlq    $1, %r14              # r14 = 2 * tsteps (half-steps)

    # r13 = 8 * n * n
    movq    %r15, %rax
    imulq   %rax, %rax            # rax = n*n
    shlq    $3, %rax
    movq    %rax, %r13

    # r11 = 8 * n
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11

    # r10 = n - 2 (max interior index)
    leaq    -2(%r15), %r10

    # r12 = end of vector part over k: 1 + ((n-2) & -4)
    # Interior k goes from 1 to n-2. Vector handles 4 at a time.
    # r12 = 1 + ((n-2) & ~3) = 1 + ((n-2) & -4)
    movq    %r10, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r12

    vmovapd c0125(%rip), %ymm15

.Lhalfstep:
    testq   %r14, %r14
    jle     .Ldone

    movq    $1, %r8               # i = 1
.Li:
    movq    $1, %r9               # j = 1
.Lj:
    # line_offset_bytes = 8 * ((i * n + j) * n)
    movq    %r8, %rax
    imulq   %r15, %rax            # rax = i * n
    addq    %r9, %rax             # rax = i*n + j
    imulq   %r15, %rax            # rax = (i*n+j)*n
    shlq    $3, %rax              # rax = 8 * (i*n+j)*n

    # rbx = source line pointer (A + offset)
    leaq    (%rdx,%rax), %rbx
    # rbp = destination line pointer (B + offset)
    leaq    (%rcx,%rax), %rbp

    # Vector part: k from 1 while k < r12, step 4
    movq    $1, %r10a             # Use r10a? No, let's use a different reg.
    # Actually r10 is n-2. Let me use rsi as a temp? No, rsi is n but I saved it in r15.
    # Let me use rsi as k loop var for vector part.
    # Wait, I need to be careful. Let me reorganize.
    
    # For vector part: k goes 1, 5, 9, ... up to < r12
    movq    $1, %rsi              # rsi = k (vector)
.Lkvec:
    cmpq    %r12, %rsi
    jge     .Lkscal

    # src_c = rbx + 8*rsi
    # dst_c = rbp + 8*rsi
    # We process 4 doubles at k, k+1, k+2, k+3
    
    # Load center (4 doubles)
    vmovupd (%rbx,%rsi,8), %ymm0
    
    # Load i-1: (rbx - r13) + 8*rsi
    movq    %rbx, %rax
    subq    %r13, %rax
    vmovupd (%rax,%rsi,8), %ymm1   # i-1
    
    # Load i+1: (rbx + r13) + 8*rsi
    movq    %rbx, %rax
    addq    %r13, %rax
    vmovupd (%rax,%rsi,8), %ymm2   # i+1
    
    # Load j-1: (rbx - r11) + 8*rsi
    movq    %rbx, %rax
    subq    %r11, %rax
    vmovupd (%rax,%rsi,8), %ymm3   # j-1
    
    # Load j+1: (rbx + r11) + 8*rsi
    movq    %rbx, %rax
    addq    %r11, %rax
    vmovupd (%rax,%rsi,8), %ymm4   # j+1
    
    # Load k-1: rbx + 8*(rsi-1) = rbx + 8*rsi - 8
    leaq    -8(%rbx,%rsi,8), %rax
    vmovupd (%rax), %ymm5          # k-1
    
    # Load k+1: rbx + 8*(rsi+1) = rbx + 8*rsi + 8
    leaq    8(%rbx,%rsi,8), %rax
    vmovupd (%rax), %ymm6          # k+1
    
    # d_i = (i+1) - 2*center + (i-1)
    vaddpd  %ymm1, %ymm2, %ymm1   # ymm1 = (i-1) + (i+1)
    vsubpd  %ymm0, %ymm1, %ymm1   # ymm1 = (i-1) + (i+1) - center
    vsubpd  %ymm0, %ymm1, %ymm1   # ymm1 = d_i
    
    # d_j = (j+1) - 2*center + (j-1)
    vaddpd  %ymm3, %ymm4, %ymm3   # ymm3 = (j-1) + (j+1)
    vsubpd  %ymm0, %ymm3, %ymm3   # ymm3 = (j-1) + (j+1) - center
    vsubpd  %ymm0, %ymm3, %ymm3   # ymm3 = d_j
    
    # d_k = (k+1) - 2*center + (k-1)
    vaddpd  %ymm5, %ymm6, %ymm5   # ymm5 = (k-1) + (k+1)
    vsubpd  %ymm0, %ymm5, %ymm5   # ymm5 = (k-1) + (k+1) - center
    vsubpd  %ymm0, %ymm5, %ymm5   # ymm5 = d_k
    
    # total = d_i + d_j + d_k
    vaddpd  %ymm1, %ymm3, %ymm1   # ymm1 = d_i + d_j
    vaddpd  %ymm1, %ymm5, %ymm1   # ymm1 = total
    
    # result = center + 0.125 * total
    vmulpd  %ymm15, %ymm1, %ymm1  # ymm1 = 0.125 * total
    vaddpd  %ymm0, %ymm1, %ymm1   # ymm1 = result
    
    # Store to dst
    vmovupd %ymm1, (%rbp,%rsi,8)
    
    addq    $4, %rsi
    jmp     .Lkvec

.Lkscal:
    # Scalar part: k from max(1, r12) to n-2
    # But r12 = 1 + ((n-2)&-4). If n-2 >= 1, r12 > 1.
    # Actually if n=3, n-2=1, r12 = 1 + (1&-4) = 1 + 0 = 1. So vector part doesn't run (1 >= 1).
    # Scalar starts at r12 which is 1. Good.
    # But wait, if n is small, we need to make sure we don't start before 1.
    # r12 is always >= 1 since (n-2)&-4 >= 0 for n>=2.
    # Interior k: 1 to n-2 inclusive.
    
    movq    $1, %rsi
    cmpq    %r12, %rsi
    jl      .Lscal_start
    movq    %r12, %rsi            # Start from r12 if r12 > 1

.Lscal_start:
    cmpq    %r10, %rsi            # r10 = n-2
    jg      .Lnextj

.Lkscal_loop:
    # c = rbx + 8*rsi
    leaq    (%rbx,%rsi,8), %rax
    
    # Load center
    vmovsd  (%rax), %xmm0
    
    # i-1
    movq    %rax, %rcx
    subq    %r13, %rcx
    vmovsd  (%rcx), %xmm1
    
    # i+1
    movq    %rax, %rcx
    addq    %r13, %rcx
    vmovsd  (%rcx), %xmm2
    
    # j-1
    movq    %rax, %rcx
    subq    %r11, %rcx
    vmovsd  (%rcx), %xmm3
    
    # j+1
    movq    %rax, %rcx
    addq    %r11, %rcx
    vmovsd  (%rcx), %xmm4
    
    # k-1
    vmovsd  -8(%rax), %xmm5
    
    # k+1
    vmovsd  8(%rax), %xmm6
    
    # d_i
    vaddsd  %xmm1, %xmm2, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    
    # d_j
    vaddsd  %xmm3, %xmm4, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    
    # d_k
    vaddsd  %xmm5, %xmm6, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    
    # total
    vaddsd  %xmm1, %xmm3, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm1
    
    # result
    vmulsd  c0125(%rip), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    
    # Store
    leaq    (%rbp,%rsi,8), %rcx
    vmovsd  %xmm1, (%rcx)
    
    addq    $1, %rsi
    cmpq    %r10, %rsi
    jle     .Lkscal_loop

.Lnextj:
    addq    $1, %r9
    cmpq    %r10, %r9
    jle     .Lj

    addq    $1, %r8
    cmpq    %r10, %r8
    jle     .Li

    # Swap A and B (rdx and rcx)
    xchgq   %rdx, %rcx
    
    decq    %r14
    jg      .Lhalfstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
