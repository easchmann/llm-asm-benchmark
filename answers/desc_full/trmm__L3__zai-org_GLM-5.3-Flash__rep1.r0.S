# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes  B <- alpha * A^T * B,  where A is m x m unit lower triangular
# and A, B are row-major.  Only the strictly-lower entries A[k][i] (k > i)
# of A are used, plus the implicit unit diagonal.
#
# Algorithm:
#   for k = 1 .. m-1:                     # stage k reads original row B[k]
#       for i = 0 .. k-1:
#           B[i][:] += A[k][i] * B[k][:]
#   B[:][:] *= alpha
#
# Correctness of the in-place update: row B[k] is used as a source only at
# stage k, but is only written as a target by stages k' > k (targets of a
# stage are rows i < k').  Hence every source read sees the original value.
#
    .text
    .p2align 4
    .globl trmm
    .type  trmm, @function
trmm:
# System V: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    mov    %rsi, %r12                # r12 = n (column count of B)
    mov    %rsi, %r14
    shl    $3, %r14                  # r14 = 8*n  (byte stride of B rows)
    mov    %rdi, %r15
    shl    $3, %r15                  # r15 = 8*m  (byte stride of A rows)
    mov    %rdi, %r13
    dec    %r13                      # number of stages = m - 1
    test   %r13, %r13
    jz     .Lscale                   # m == 1: nothing to accumulate

    mov    $1, %rbx                  # k = 1
.Lkloop:
    mov    %r15, %rax
    imul   %rbx, %rax                # k * 8*m bytes
    lea    (%rax,%rdx), %r8          # r8 = &A[k][0]
    mov    %r14, %rax
    imul   %rbx, %rax                # k * 8*n bytes
    lea    (%rax,%rcx), %r9          # r9 = &B[k][0]
    mov    %rbx, %rbp                # i runs over 0 .. k-1 iterations
    mov    %rcx, %r10                # r10 = &B[i][0], starting i = 0
.Liloop:
    movsd  (%r8), %xmm2              # a = A[k][i]
    vbroadcastsd %xmm2, %ymm2        # broadcast a across the ymm
    mov    %r12, %rax                # countdown over columns of B
.Ljloop:
    sub    $4, %rax                  # try to take a block of 4 columns
    jl     .Ltail
    vmulpd  (%r9,%rax,8), %ymm2, %ymm1   # a * B[k][j .. j+3]
    vaddpd  (%r10,%rax,8), %ymm1, %ymm1  # += B[i][j .. j+3]
    vmovupd %ymm1, (%r10,%rax,8)
    test   %rax, %rax
    jnz    .Ljloop
    jmp    .Lnexti
.Ltail:
    add    $4, %rax                  # rax = remaining count R in 1..3
    xor    %r11, %r11                # remaining columns are indices 0..R-1
.Lstail:
    cmp    %rax, %r11
    jge    .Lnexti
    vmulsd  (%r9,%r11,8), %xmm2, %xmm3
    vaddsd  (%r10,%r11,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r11,8)
    inc    %r11
    jmp    .Lstail
.Lnexti:
    add    $8, %r8                   # next A[k][i]
    add    %r14, %r10                # next B row i
    dec    %rbp
    jnz    .Liloop
    inc    %rbx                      # k++
    dec    %r13
    jnz    .Lkloop

.Lscale:
    vbroadcastsd %xmm0, %ymm2        # broadcast alpha
    mov    %rdi, %rax
    imul   %r12, %rax                # total element count m*n
.Lsjloop:
    sub    $4, %rax
    jl     .Lsrest
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)
    test   %rax, %rax
    jnz    .Lsjloop
    jmp    .Ldone
.Lsrest:
    add    $4, %rax                  # rax = remaining count R in 1..3
    xor    %r11, %r11
.Lsstail:
    cmp    %rax, %r11
    jge    .Ldone
    vmulsd  (%rcx,%r11,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rcx,%r11,8)
    inc    %r11
    jmp    .Lsstail
.Ldone:
    vzeroupper
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
.size trmm, .-trmm

.section .note.GNU-stack,"",@progbits
