.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    xorl    %eax, %eax                # i = 0

.Lloop_i:
    cmpq    %rdi, %rax                # i < n?
    jge     .Ldone

    movq    %rax, %r8                 # r8 = i
    imulq   %rdi, %r8                 # r8 = i * n  (offset for row i)

    xorl    %r9d, %r9d                # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0       # sum = 0.0 (scalar)

.Lloop_j:
    cmpq    %rax, %r9                 # j > i?
    jg      .Lstore_row

    # Load element L[i][j] and x[j]
    movq    %r9, %r10                 # j
    addq    %r8, %r10                 # idx = i*n + j
    vmovsd  (%rsi,%r10,8), %xmm1      # L[i][j]
    vmovsd  (%rdx,%r9,8), %xmm2       # x[j]
    vmulsd  %xmm1, %xmm2, %xmm1       # L[i][j] * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0       # sum += term
    
    incq    %r9
    jmp     .Lloop_j

.Lstore_row:
    vmovsd  %xmm0, (%rcx,%rax,8)      # y[i] = sum

    incq    %rax                      # i++
    jmp     .Lloop_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
