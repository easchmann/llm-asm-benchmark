# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention:
#   rdi = n (long)
#   rsi = L (const double *)
#   rdx = x (const double *)
#   rcx = y (double *)
#
# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
# L is n x n row-major, only lower triangle used.

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # n
    movq    %rsi, %r15          # L
    movq    %rdx, %r12          # x
    movq    %rcx, %r13          # y

    testq   %r14, %r14
    je      .Lfinish

    movq    $0, %rbx            # i = 0

.Lrow_loop:
    # rbx = i
    # Compute row_base = L + i * n * 8
    # row_base = r15 + rbx * r14 * 8
    # Compute rbx * r14 first
    movq    %rbx, %rax
    imulq   %r14, %rax          # rax = i * n
    leaq    ( %rax, %rax, 4 ), %rax  # rax = i * n * 5
    subq    %rax, %rax          # this is wrong, let me redo
    
    # Let me just do it step by step:
    # offset_bytes = i * n * 8
    # i * n = rax (already computed as i*n)
    # offset_bytes = (i*n) * 8
    # So: leaq with shift or imul by 8
    movq    %rbx, %rax
    imulq   %r14, %rax          # rax = i * n
    shlq    $3, %rax            # rax = i * n * 8
    addq    %r15, %rax          # rax = &L[i][0] (row_base)

    # Inner loop: j = 0 to i
    # Accumulate in xmm0
    xorps   %xmm0, %xmm0        # sum = 0.0
    movq    $0, %rcx            # j = 0

    # Loop while rcx <= rbx (i)
.Lcol_loop:
    # Load L[i][j] = *(double*)(rax + rcx*8)
    movsd   (%rax, %rcx, 8), %xmm1
    # Load x[j] = *(double*)(r12 + rcx*8)
    movsd   (%r12, %rcx, 8), %xmm2
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to accumulator
    addsd   %xmm1, %xmm0
    
    # Increment j
    incq    %rcx
    # Compare: continue while rcx <= rbx
    cmpq    %rbx, %rcx
    jle     .Lcol_loop

    # Store y[i] = sum
    # y[i] is at r13 + rbx*8
    movsd   %xmm0, (%r13, %rbx, 8)

    # Increment i
    incq    %rbx
    # Compare: continue while rbx < n (r14)
    cmpq    %r14, %rbx
    jl      .Lrow_loop

.Lfinish:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
