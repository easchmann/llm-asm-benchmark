    .text
    .globl  trmm
    .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B
#
# Computes B <- alpha * A^T * B, where A is unit lower triangular.
# Since A^T is unit upper triangular:
#   (A^T B)(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j)
# Rows are processed in increasing order of i, so that the rows k > i
# of B that are read have not been overwritten yet.  The unit diagonal
# is implicit; only A(k,i) with k > i are read from A.
#
# The inner work is vectorized across the n columns (4 doubles per
# AVX register), with a scalar tail for the remaining n % 4 columns.

trmm:
    pushq   %rbx
    pushq   %r12
    subq    $8, %rsp

    movq    %xmm0, (%rsp)           # save alpha on the stack
    vbroadcastsd (%rsp), %ymm7      # alpha in all 4 lanes

    movq    %rsi, %r12
    andq    $-4, %r12               # n rounded down to a multiple of 4

    xorq    %r8, %r8                # i = 0
.L_i_loop:
    cmpq    %rdi, %r8
    jge     .L_done

    # r9 = &B[i*n]
    movq    %r8, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r9

    xorq    %r10, %r10              # j = 0

    #---------------- vector loop over columns (4 at a time) ----------------
.L_j_vec:
    cmpq    %r12, %r10
    jge     .L_j_scalar_start

    vmovupd (%r9,%r10,8), %ymm0     # sum = B(i, j..j+3)

    leaq    1(%r8), %rbx            # k = i + 1
    leaq    1(%r8), %rax
    imulq   %rdi, %rax
    addq    %r8, %rax               # (i+1)*m + i
    leaq    (%rdx,%rax,8), %r11     # r11 = &A[k*m + i]
    leaq    (%r9,%rsi,8), %rax      # rax = &B[k*n]

    cmpq    %rdi, %rbx
    jge     .L_k_vec_done
.L_k_vec:
    vbroadcastsd (%r11), %ymm1      # A(k,i)
    vmovupd (%rax,%r10,8), %ymm2    # B(k, j..j+3)
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0     # sum += A(k,i) * B(k, j..j+3)
    leaq    (%r11,%rdi,8), %r11     # next row of A
    leaq    (%rax,%rsi,8), %rax     # next row of B
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L_k_vec
.L_k_vec_done:

    vmulpd  %ymm7, %ymm0, %ymm0     # alpha * sum
    vmovupd %ymm0, (%r9,%r10,8)     # store B(i, j..j+3)

    addq    $4, %r10
    jmp     .L_j_vec

    #---------------- scalar remainder over columns ----------------
.L_j_scalar_start:
    cmpq    %rsi, %r10
    jge     .L_i_next
.L_j_scalar:
    vmovsd  (%r9,%r10,8), %xmm0     # sum = B(i,j)

    leaq    1(%r8), %rbx            # k = i + 1
    leaq    1(%r8), %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %r11     # r11 = &A[k*m + i]
    leaq    (%r9,%rsi,8), %rax      # rax = &B[k*n]

    cmpq    %rdi, %rbx
    jge     .L_k_scalar_done
.L_k_scalar:
    vmovsd  (%r11), %xmm1           # A(k,i)
    vmulsd  (%rax,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += A(k,i) * B(k,j)
    leaq    (%r11,%rdi,8), %r11
    leaq    (%rax,%rsi,8), %rax
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L_k_scalar
.L_k_scalar_done:

    vmulsd  (%rsp), %xmm0, %xmm0    # alpha * sum
    vmovsd  %xmm0, (%r9,%r10,8)     # store B(i,j)

    incq    %r10
    cmpq    %rsi, %r10
    jl      .L_j_scalar

.L_i_next:
    incq    %r8
    jmp     .L_i_loop

.L_done:
    vzeroupper
    addq    $8, %rsp
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
