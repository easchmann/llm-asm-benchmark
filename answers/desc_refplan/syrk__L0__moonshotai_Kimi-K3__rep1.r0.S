    .text
    .globl  syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register use:
#   rbx = m & -4 (multiple-of-4 vector trip count), callee-saved
#   r9  = pointer to C row i (advances by 8*n)
#   rdx = i (reused after C base is moved to r9)
#   r8  = pointer to A row i (advances by 8*m)
#   r10 = pointer to A row j (restarted at A each i, advances by 8*m)
#   r11 = j,  rax = k
#   ymm2 = dot-product accumulator, ymm3 = temporary
#   xmm0, xmm1 keep alpha, beta throughout

syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx              # rbx = m & -4
    movq    %rdx, %r9              # r9 = &C[0][0]
    movq    %rcx, %r8              # r8 = &A[0][0]
    xorl    %edx, %edx             # i = 0

.Lrow:
    cmpq    %rdi, %rdx             # while (i < n)
    jge     .Ldone
    movq    %rcx, %r10             # r10 = &A[0][0]  (row j = 0)
    xorl    %r11d, %r11d           # j = 0

.Lcol:
    # d = dot(A[i][0..m-1], A[j][0..m-1])
    vxorpd  %ymm2, %ymm2, %ymm2    # accumulator = 0
    xorl    %eax, %eax             # k = 0
.Lvec:
    cmpq    %rbx, %rax             # vector part: k < (m & -4)
    jge     .Lvecdone
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lvec
.Lvecdone:
    # reduce 4 lanes of ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Lscalar:
    cmpq    %rsi, %rax             # scalar tail: k < m
    jge     .Lscalardone
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lscalar
.Lscalardone:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10    # r10 = &A[j+1][0]
    incq    %r11                   # j++
    cmpq    %rdx, %r11             # while (j <= i)
    jle     .Lcol

    leaq    (%r9,%rdi,8), %r9      # r9 = &C[i+1][0]
    leaq    (%r8,%rsi,8), %r8      # r8 = &A[i+1][0]
    incq    %rdx                   # i++
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
