.text
.globl trmm
.type trmm,@function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes B := alpha * A^T * B where A is unit lower triangular (m x m),
# B is m x n, both row-major.
#
# (A^T * B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
#
# We process rows i = 0 .. m-1 in increasing order. When processing row i,
# rows k > i are still untouched (original values), which is exactly what
# we need, and row i's original value is still intact when used by row i-1.

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rdi, %r8       # m
    movq    %rsi, %r9       # n
    movq    %rdx, %r10      # A
    movq    %rcx, %r11      # B
    movsd   %xmm0, %xmm15   # alpha

    movq    %r8, %rax
    shlq    $3, %rax
    movq    %rax, %r12      # A row stride in bytes (m*8)

    movq    %r9, %rax
    shlq    $3, %rax
    movq    %rax, %r13      # B row stride in bytes (n*8)

    xorq    %r14, %r14      # i = 0

.Lrow_loop:
    cmpq    %r8, %r14
    jge     .Ldone

    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax), %rbx   # rbx = &B[i][0]

    leaq    1(%r14), %rcx        # k = i + 1

.Lk_loop:
    cmpq    %r8, %rcx
    jge     .Lk_done

    movq    %rcx, %rax
    imulq   %r12, %rax
    leaq    (%r10, %rax), %rsi   # rsi = &A[k][0]
    movsd   (%rsi, %r14, 8), %xmm1   # xmm1 = A[k][i]

    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax), %rsi   # rsi = &B[k][0]

    xorq    %rdx, %rdx           # j = 0

.Lj_vec_check:
    movq    %r9, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lj_scalar_setup

    vbroadcastsd %xmm1, %ymm2
    vmovupd (%rsi, %rdx, 8), %ymm3
    vmovupd (%rbx, %rdx, 8), %ymm4
    vfmadd231pd %ymm3, %ymm2, %ymm4
    vmovupd %ymm4, (%rbx, %rdx, 8)
    addq    $4, %rdx
    jmp     .Lj_vec_check

.Lj_scalar_setup:
    cmpq    %r9, %rdx
    jge     .Lj_done

.Lj_scalar_loop:
    movsd   (%rsi, %rdx, 8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   (%rbx, %rdx, 8), %xmm3
    movsd   %xmm3, (%rbx, %rdx, 8)
    incq    %rdx
    cmpq    %r9, %rdx
    jl      .Lj_scalar_loop

.Lj_done:
    incq    %rcx
    jmp     .Lk_loop

.Lk_done:
    xorq    %rdx, %rdx

.Lscale_vec_check:
    movq    %r9, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .Lscale_scalar_setup

    vbroadcastsd %xmm15, %ymm5
    vmovupd (%rbx, %rdx, 8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%rbx, %rdx, 8)
    addq    $4, %rdx
    jmp     .Lscale_vec_check

.Lscale_scalar_setup:
    cmpq    %r9, %rdx
    jge     .Lscale_done

.Lscale_scalar_loop:
    movsd   (%rbx, %rdx, 8), %xmm6
    mulsd   %xmm15, %xmm6
    movsd   %xmm6, (%rbx, %rdx, 8)
    incq    %rdx
    cmpq    %r9, %rdx
    jl      .Lscale_scalar_loop

.Lscale_done:
    incq    %r14
    jmp     .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
