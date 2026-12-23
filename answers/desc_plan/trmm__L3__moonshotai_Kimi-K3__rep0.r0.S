    .text
    .globl  trmm
    .type   trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes, for i ascending (required for correct in-place semantics):
#   B(i,j) := alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j) )
# Only the strictly-subdiagonal entries of A are read.
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    leaq    (,%rdi,8), %r9      # r9  = sA = 8*m      (A row stride, bytes)
    leaq    (,%rsi,8), %r10     # r10 = sB = 8*n      (B row stride, bytes)
    leaq    (%rdx,%r9), %rax    # rax = pAcol = &A(1,0) = &A(i+1,i) for i=0
    movq    %rcx, %r11          # r11 = pRowI = &B(0,0)
    leaq    -4(%rsi), %rcx      # rcx = nv = n-4      (vector-loop bound)
    vbroadcastsd %xmm0, %ymm7   # ymm7 = alpha in all 4 lanes
    xorl    %r8d, %r8d          # i = 0

.Louter_row:
    xorl    %ebx, %ebx          # j = 0

    # ---- vector loop: process columns j..j+3 while j <= n-4 ----
    jmp     .Lvec_test
.Lvec_body:
    leaq    (%r11,%rbx,8), %rdx # rdx = pDest = &B(i,j)
    vmovupd (%rdx), %ymm4       # vacc = B(i, j..j+3)
    movq    %rax, %r12          # r12 = pA = &A(i+1,i)
    leaq    (%rdx,%r10), %r13   # r13 = pB = &B(i+1,j)
    leaq    1(%r8), %rbp        # k = i+1
    jmp     .Lkvec_test
.Lkvec_body:
    vbroadcastsd (%r12), %ymm6  # ymm6 = A(k,i) in all lanes
    vmulpd  (%r13), %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4 # vacc += A(k,i) * B(k, j..j+3)
    addq    %r9, %r12           # pA += sA   (next row of A)
    addq    %r10, %r13          # pB += sB   (next row of B)
    addq    $1, %rbp            # k++
.Lkvec_test:
    cmpq    %rbp, %rdi          # k < m ?
    jg      .Lkvec_body
    vmulpd  %ymm7, %ymm4, %ymm4 # vacc *= alpha
    vmovupd %ymm4, (%rdx)       # store B(i, j..j+3)
    addq    $4, %rbx            # j += 4
.Lvec_test:
    cmpq    %rcx, %rbx          # j <= n-4 ?  (signed; skips if n < 4)
    jle     .Lvec_body

    # ---- scalar remainder: remaining columns (or all columns if n < 4) ----
    jmp     .Lscal_test
.Lscal_body:
    leaq    (%r11,%rbx,8), %rdx # rdx = pDest = &B(i,j)
    vmovsd  (%rdx), %xmm4       # sacc = B(i,j)
    movq    %rax, %r12          # r12 = pA = &A(i+1,i)
    leaq    (%rdx,%r10), %r13   # r13 = pB = &B(i+1,j)
    leaq    1(%r8), %rbp        # k = i+1
    jmp     .Lkscal_test
.Lkscal_body:
    vmovsd  (%r12), %xmm5       # A(k,i)
    vmulsd  (%r13), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4 # sacc += A(k,i) * B(k,j)
    addq    %r9, %r12
    addq    %r10, %r13
    addq    $1, %rbp
.Lkscal_test:
    cmpq    %rbp, %rdi          # k < m ?
    jg      .Lkscal_body
    vmulsd  %xmm0, %xmm4, %xmm4 # sacc *= alpha
    vmovsd  %xmm4, (%rdx)       # store B(i,j)
    addq    $1, %rbx            # j++
.Lscal_test:
    cmpq    %rsi, %rbx          # j < n ?
    jl      .Lscal_body

    addq    %r10, %r11          # pRowI += sB        -> &B(i+1,0)
    leaq    8(%rax,%r9), %rax   # pAcol += sA + 8    -> &A(i+2,i+1)
    addq    $1, %r8             # i++
    cmpq    %rdi, %r8           # i < m ?
    jl      .Louter_row

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
