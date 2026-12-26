# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V: m=%rdi, n=%rsi, A=%rdx, B=%rcx, alpha=%xmm0
#
# Rows of B are processed in increasing i, so when row i is updated with
# B[i][j] += A[k][i]*B[k][j] (k>i), rows k>i have not been overwritten yet.
# The diagonal of A is implicit 1 (row i itself is just scaled by alpha);
# entries of A with k <= i are never read.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha in all 4 lanes
    movq    %rsi, %r12
    andq    $-4, %r12               # r12 = n & -4 (AVX part bound)

    xorq    %r9, %r9                # i = 0
    movq    %rcx, %r8               # r8 = &B[i][0]

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    movq    %r9, %r11
    incq    %r11                    # k = i + 1
    leaq    (%r8,%rsi,8), %r10      # r10 = &B[k][0] (row below row i)

    # rax = &A[k][i] = A + 8*((i+1)*m + i)
    movq    %r9, %rax
    imulq   %rdi, %rax              # i*m
    addq    %rdi, %rax              # (i+1)*m
    addq    %r9, %rax               # (i+1)*m + i
    leaq    (%rdx,%rax,8), %rax

.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lscale_row

    vbroadcastsd (%rax), %ymm2      # ymm2 = A[k][i] in all lanes

    xorq    %rbx, %rbx              # j = 0
.Lk_vec:
    cmpq    %r12, %rbx
    jge     .Lk_tail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  (%r10,%rbx,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lk_vec
.Lk_tail:                            # scalar tail, j from r12 to n
    cmpq    %rsi, %rbx
    jge     .Lk_next
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  (%r10,%rbx,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lk_tail
.Lk_next:
    incq    %r11
    leaq    (%rax,%rdi,8), %rax     # advance &A[k][i] by one row of A
    leaq    (%r10,%rsi,8), %r10     # advance &B[k][0] by one row of B
    jmp     .Lk_loop

.Lscale_row:                         # B[i][j] = alpha * B[i][j]
    xorq    %rbx, %rbx              # j = 0
.Ls_vec:
    cmpq    %r12, %rbx
    jge     .Ls_tail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Ls_vec
.Ls_tail:
    cmpq    %rsi, %rbx
    jge     .Lrow_next
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Ls_tail

.Lrow_next:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8       # next row of B
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm
