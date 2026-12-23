.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    xorl    %eax, %eax                # i = 0

.Lloop_i:
    cmpq    %rdi, %rax                # i < n?
    jge     .Ldone

    movq    %rax, %r8                 # r8 = i
    imulq   %rdi, %r8                 # r8 = i * n  (offset for row i)

    xorl    %r9d, %r9d                # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0       # sum = 0.0 (four doubles)
    xorl    %r10d, %r10d              # vector index counter

.Lloop_j:
    cmpq    %rax, %r9                 # j <= i?
    jg      .Lstore

    # Load four elements from L and x if possible, else scalar
    movq    %r9, %r11                 # j
    addq    %r8, %r11                 # idx = i*n + j
    leaq    (%rsi,%r11,8), %r12       # &L[idx]
    leaq    (%rdx,%r9,8), %r13        # &x[j]

    # Process 4 double at a time if j+3 <= i and aligned (assume unaligned ok)
    movq    %r9, %r14
    addq    $3, %r14
    cmpq    %rax, %r14
    jg      .Lscalar

    vmovupd (%r12), %ymm1             # L[i][j..j+3]
    vmovupd (%r13), %ymm2             # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lloop_j

.Lscalar:
    movsd   (%r12), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # sum[0] += term
    incq    %r9
    jmp     .Lloop_j

.Lstore:
    # Horizontal sum of ymm0 (4 doubles)
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0       # after this, ymm0 contains sum in low 2 words

    # Extract scalar sum (first element)
    vmovsd  %xmm0, (%rcx,%rax,8)      # y[i] = sum

    incq    %rax                      # i++
    jmp     .Lloop_i

.Ldone:
    vzeroupper
    popq    %rbp
    ret
