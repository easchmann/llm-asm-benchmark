    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp            # space for locals

    # Save parameters
    movq    %rdi, %r15            # n
    movq    %rsi, %r14            # m
    movsd   %xmm0, -8(%rbp)       # alpha
    movsd   %xmm1, -16(%rbp)      # beta
    movq    %rdx, %r13            # C
    movq    %rcx, %r12            # A

    # Loop over i = 0 to n-1
    xorq    %r10, %r10            # i = 0
.Li_loop:
    cmpq    %r15, %r10
    jge     .Ldone

    # j loop: j = 0 to i
    xorq    %r11, %r11            # j = 0
.Lj_loop:
    cmpq    %r10, %r11
    jg      .Lnext_i

    # Compute C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
    # A[i][0] address: A + (i*m)*8
    movq    %r10, %rax
    imulq   %r14, %rax            # i*m
    leaq    (%r12,%rax,8), %rcx   # A[i]

    # A[j][0] address: A + (j*m)*8
    movq    %r11, %rax
    imulq   %r14, %rax            # j*m
    leaq    (%r12,%rax,8), %rdx   # A[j]

    # k = 0, accumulate in xmm6 (but must preserve xmm6 across calls – we don't call anything, but still use xmm6 as it's volatile? Actually xmm6 is callee-saved in SysV! We must not use it)
    # Instead we use xmm2 as accumulator.
    xorpd   %xmm2, %xmm2          # acc = 0.0

    # scalar loop for k
    xorq    %r8, %r8              # k = 0
.Lk_loop:
    cmpq    %r14, %r8
    jge     .Lfinish_k

    # Load A[i][k] and A[j][k]
    movsd   (%rcx,%r8,8), %xmm3
    movsd   (%rdx,%r8,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %r8
    jmp     .Lk_loop

.Lfinish_k:
    # acc = xmm2

    # Load C[i][j]
    movq    %r10, %rax
    imulq   %r15, %rax            # i*n
    addq    %r11, %rax            # + j
    leaq    (%r13,%rax,8), %rbx   # address of C[i][j]
    movsd   (%rbx), %xmm3         # C[i][j]

    # beta * C[i][j]
    movsd   -16(%rbp), %xmm4
    mulsd   %xmm4, %xmm3

    # alpha * sum
    movsd   -8(%rbp), %xmm5
    mulsd   %xmm5, %xmm2

    # Add them
    addsd   %xmm3, %xmm2

    # Store to C[i][j]
    movsd   %xmm2, (%rbx)

    # next j
    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
