    .text
    .globl  trmm
    .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Row i is replaced in place by
#     B[i][*] = alpha * ( B[i][*] + sum_{k=i+1}^{m-1} A[k][i] * B[k][*] )
# Rows are processed in increasing i, so rows k > i are still unmodified.
#
# Register use:
#   r9  = i, r8  = &B[i*n]          (advances by 8*n per row)
#   r11 = k, r10 = &B[k*n]          (advances by 8*n per k)
#   rax = &A[k*m + i]               (advances by 8*m per k)
#   rbx = j, r12 = n & -4           (vector bound)
#   ymm0 = alpha broadcast, ymm2 = A[k][i] broadcast, ymm3/ymm4 temps

trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm0          # ymm0 = {alpha, alpha, alpha, alpha}

    movq    %rsi, %r12
    andq    $-4, %r12                  # r12 = n rounded down to multiple of 4

    xorl    %r9d, %r9d                 # i = 0
    movq    %rcx, %r8                  # r8 = &B[0*n]

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Lreturn

    # k = i + 1
    leaq    1(%r9), %r11
    # r10 = &B[(i+1)*n] = r8 + 8*n
    leaq    (%r8,%rsi,8), %r10
    # rax = &A[(i+1)*m + i] = A + 8*(i*m + m + i)
    movq    %r9, %rax
    imulq   %rdi, %rax
    addq    %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lk_done

    vbroadcastsd (%rax), %ymm2         # ymm2 = {A[k][i], ...}; xmm2 low lane too

    xorl    %ebx, %ebx                 # j = 0
.Lj_vec:
    cmpq    %r12, %rbx
    jge     .Lj_scalar
    vmovupd (%r8,%rbx,8), %ymm3        # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4       # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lj_vec
.Lj_scalar:
    cmpq    %rsi, %rbx
    jge     .Lj_done
    vmovsd  (%r10,%rbx,8), %xmm4       # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r8,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lj_scalar
.Lj_done:

    incq    %r11                       # k++
    leaq    (%r10,%rsi,8), %r10        # next row of B
    leaq    (%rax,%rdi,8), %rax        # next entry of column i of A
    jmp     .Lk_loop
.Lk_done:

    # scale row i by alpha
    xorl    %ebx, %ebx                 # j = 0
.Lscale_vec:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lscale_vec
.Lscale_scalar:
    cmpq    %rsi, %rbx
    jge     .Lscale_done
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lscale_scalar
.Lscale_done:

    incq    %r9                        # i++
    leaq    (%r8,%rsi,8), %r8          # next row of B
    jmp     .Lrow_loop

.Lreturn:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
