    .text
    .globl  syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register use:
#   rbx = m & -4 (vectorizable element count)   r9  = C row i pointer
#   r8  = A row i pointer                       r10 = A row j pointer
#   rdx = i                                     r11 = j
#   rax = k                                     ymm2 = dot-product accumulator

syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx                   # rbx = m & -4

    movq    %rdx, %r9                   # r9 = &C[0][0] (row 0 of C)
    movq    %rcx, %r8                   # r8 = &A[0][0] (row 0 of A)
    xorl    %edx, %edx                  # i = 0 (rdx no longer holds C)

.Lrow:
    movq    %rcx, %r10                  # r10 = &A[0][0] (row 0 of A)
    xorl    %r11d, %r11d                # j = 0

.Lcol:
    # d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax                  # k = 0

.Lvec_loop:
    cmpq    %rbx, %rax                  # while k < (m & -4)
    jae     .Lvec_done
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lvec_loop
.Lvec_done:
    # horizontal sum of the 4 lanes of ymm2 into xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Ltail_loop:
    cmpq    %rsi, %rax                  # while k < m
    jae     .Ltail_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %rax
    jmp     .Ltail_loop
.Ltail_done:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3  # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10         # advance A row j pointer by m
    addq    $1, %r11                    # j++
    cmpq    %rdx, %r11
    jle     .Lcol                       # repeat while j <= i

    leaq    (%r9,%rdi,8), %r9           # advance C row i pointer by n
    leaq    (%r8,%rsi,8), %r8           # advance A row i pointer by m
    addq    $1, %rdx                    # i++
    cmpq    %rdi, %rdx
    jl      .Lrow                       # repeat while i < n

    popq    %rbx
    vzeroupper
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
