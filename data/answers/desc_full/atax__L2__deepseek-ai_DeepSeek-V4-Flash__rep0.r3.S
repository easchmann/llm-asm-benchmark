    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   rdi = m
#   rsi = n  
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save registers
    movq    %rdi, %r10          # r10 = m
    movq    %rsi, %r11          # r11 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = x
    movq    %r8,  %r14          # r14 = y
    movq    %r9,  %r15          # r15 = tmp

    # Step 1: tmp[i] = sum_j A[i*n + j] * x[j] for i in [0, m)
    xorl    %ebx, %ebx          # i = 0
.Ltmp_loop:
    cmpq    %r10, %rbx
    jge     .Ltmp_done

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator vector (4 doubles)
    xorl    %eax, %eax              # j = 0

    # Compute base address of row i: A + i*n
    movq    %rbx, %rdx
    imulq   %r11, %rdx              # rdx = i*n
    shlq    $3, %rdx                # rdx = i*n*8 (bytes)
    leaq    (%r12, %rdx), %r8       # r8 = &A[i*n]

.Ltmp_inner:
    movq    %r11, %rcx
    subq    %rax, %rcx              # rcx = n - j
    cmpq    $4, %rcx
    jl      .Ltmp_scalar

    # Vector path: 4 elements
    leaq    (%r8, %rax, 8), %rcx    # &A[i*n + j]
    vmovupd (%rcx), %ymm1           # A elements
    
    leaq    (%r13, %rax, 8), %rcx   # &x[j]
    vmovupd (%rcx), %ymm2           # x elements
    
    vfmadd231pd %ymm2, %ymm1, %ymm0 # ymm0 += ymm1 * ymm2
    
    addq    $4, %rax
    jmp     .Ltmp_inner

.Ltmp_scalar:
    testq   %rax, %rax              # if j >= n, we're done
    cmpq    %r11, %rax
    jge     .Ltmp_reduce
    
    # Single element
    leaq    (%r8, %rax, 8), %rcx    # &A[i*n + j]
    vmovsd  (%rcx), %xmm1
    
    leaq    (%r13, %rax, 8), %rcx   # &x[j]
    vmovsd  (%rcx), %xmm2
    
    vfmadd231sd %xmm2, %xmm1, %xmm0
    
    incq    %rax
    jmp     .Ltmp_inner

.Ltmp_reduce:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Store tmp[i]
    movq    %r15, %rcx
    movq    %rbx, %rdx
    vmovsd  %xmm0, (%rcx, %rdx, 8)
    
    incq    %rbx
    jmp     .Ltmp_loop
.Ltmp_done:

    # Step 2: y[j] = sum_i A[i*n + j] * tmp[i] for j in [0, n)
    xorl    %ebx, %ebx              # j = 0
.Ly_loop:
    cmpq    %r11, %rbx
    jge     .Ly_done

    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator
    xorl    %eax, %eax              # i = 0

.Ly_inner:
    cmpq    %r10, %rax
    jge     .Ly_store

    # Compute address of A[i*n + j]
    movq    %rax, %rdx
    imulq   %r11, %rdx              # rdx = i*n
    shlq    $3, %rdx                # rdx = i*n*8
    leaq    (%r12, %rdx), %rcx      # rcx = &A[i*n]
    leaq    (%rcx, %rbx, 8), %rcx   # rcx = &A[i*n + j]
    vmovsd  (%rcx), %xmm1           # A element
    
    # tmp[i]
    leaq    (%r15, %rax, 8), %rcx   # &tmp[i]
    vmovsd  (%rcx), %xmm2
    
    vfmadd231sd %xmm2, %xmm1, %xmm0
    
    incq    %rax
    jmp     .Ly_inner

.Ly_store:
    vmovsd  %xmm0, (%r14, %rbx, 8)  # y[j] = result
    incq    %rbx
    jmp     .Ly_loop
.Ly_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
