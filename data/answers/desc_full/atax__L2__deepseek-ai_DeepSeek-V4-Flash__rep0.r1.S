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

    # Save sizes and pointers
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

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator vector
    xorl    %eax, %eax              # j = 0

.Ltmp_inner:
    cmpq    %r11, %rax
    jge     .Ltmp_reduce

    # Check if we can process 4 elements
    movq    %r11, %rcx
    subq    %rax, %rcx              # rcx = n - j
    cmpq    $4, %rcx
    jl      .Ltmp_scalar

    # Vector path: process 4 doubles
    # Compute address of A[i*n + j]
    movq    %r12, %rcx
    imulq   %r11, %rbx              # rbx = i*n  (save it, don't lose i)
    # Save original i before modifying rbx
    pushq   %rbx
    addq    %rbx, %rcx
    popq    %rbx                   # restore i
    leaq    (%rcx, %rax, 8), %rcx   # &A[i*n + j]
    vmovupd (%rcx), %ymm1           # load A row segment

    # Compute address of x[j]
    leaq    (%r13, %rax, 8), %rcx
    vmovupd (%rcx), %ymm2

    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq    $4, %rax
    jmp     .Ltmp_inner

.Ltmp_scalar:
    # Scalar path: process 1 double
    movq    %r12, %rcx
    imulq   %r11, %rbx
    pushq   %rbx
    addq    %rbx, %rcx
    popq    %rbx
    leaq    (%rcx, %rax, 8), %rcx   # &A[i*n + j]
    vmovsd  (%rcx), %xmm1           # load scalar A element

    leaq    (%r13, %rax, 8), %rcx
    vmovsd  (%rcx), %xmm2           # load scalar x[j]

    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rax
    jmp     .Ltmp_inner

.Ltmp_reduce:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low + high
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add pairs
    vmovddup %xmm0, %xmm1           # duplicate high double
    vaddsd  %xmm1, %xmm0, %xmm0     # sum all 4 elements

    movq    %r15, %rcx
    imulq   %r11, %rbx
    # Store tmp[i] using original i (rbx now = i)*
    vmovsd  %xmm0, (%r15, %rbx, 8)   # tmp[i] = result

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
    movq    %r12, %rcx
    imulq   %r11, %rax              # rax = i*n
    addq    %rax, %rcx
    leaq    (%rcx, %rbx, 8), %rcx   # &A[i*n + j]
    vmovsd  (%rcx), %xmm1           # load scalar A element

    # tmp[i] address
    leaq    (%r15, %rax, 8), %rcx   # &tmp[i]
    vmovsd  (%rcx), %xmm2           # tmp[i]

    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rax
    jmp     .Ly_inner

.Ly_store:
    vmovsd  %xmm0, (%r14, %rbx, 8)   # y[j] = result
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
