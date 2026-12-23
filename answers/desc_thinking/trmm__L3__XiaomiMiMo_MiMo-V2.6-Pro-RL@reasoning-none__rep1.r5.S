# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Compute: B = alpha * A^T * B, A unit lower triangular (diag = 1, only
# entries below the diagonal used: A(k,i) for k > i).
#
# (A^T * B)(i, j) = B(i,j) + sum_{k>i} A(k,i) * B(k,j)
#
# Rows are processed for i = m-1 down to 0. Since B rows with k > i are already
# written with their final values at this point, the in-place update of row i
# is correct.
#
# System V calling convention:
#   rdi = m,  rsi = n,  xmm0 = alpha,  rdx = A,  rcx = B

    .globl  trmm
    .text
trmm:
    .cfi_startproc
    pushq   %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset 6, -16
    movq    %rsp, %rbp
    .cfi_def_cfa_register 6
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movsd   %xmm0, %xmm15       # alpha
    movq    %rsi, %r8           # n
    movq    %rdi, %rbx          # m
    movq    %rdx, %r12          # A
    movq    %rcx, %r15          # B

    testq   %rbx, %rbx
    jle     .Ldone
    testq   %r8, %r8
    jle     .Ldone

    movq    %rbx, %r13          # i = m
.Lrow_loop:
    decq    %r13                # i = m-1 ... 0

    xorq    %rdi, %rdi          # j = 0

    # Do vectorized chunks of 4 first if n >= 4
    cmpq    $4, %r8
    jl      .Lscalar_col_loop

.Lvec_col_loop:
    movq    %r8, %rax
    subq    %rdi, %rax          # remaining columns
    cmpq    $4, %rax
    jl      .Lscalar_col_loop

    # rsi = i*n + j
    movq    %r13, %rsi
    imulq   %r8, %rsi
    addq    %rdi, %rsi

    vmovupd (%r15,%rsi,8), %ymm0    # B(i, j..j+3)
    vxorpd  %ymm1, %ymm1, %ymm1     # acc = 0

    movq    %r13, %rdx
    imulq   %rbx, %rdx          # i*m (A row offset)

    leaq    1(%r13), %r9
.Lvec_k_loop:
    cmpq    %rbx, %r9
    jge     .Lvec_k_done

    leaq    (%rdx,%r9), %rax
    vmovsd  (%r12,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2       # A(k,i) broadcast

    movq    %r9, %rax
    imulq   %r8, %rax
    addq    %rdi, %rax
    vmovupd (%r15,%rax,8), %ymm3    # B(k, j..j+3)

    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    incq    %r9
    jmp     .Lvec_k_loop

.Lvec_k_done:
    vaddpd  %ymm1, %ymm0, %ymm0
    vbroadcastsd %xmm15, %ymm2
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rsi,8)

    addq    $4, %rdi
    jmp     .Lvec_col_loop

.Lscalar_col_loop:
    cmpq    %r8, %rdi
    jge     .Lrow_done

.Lcol_loop:
    movq    %r13, %rsi
    imulq   %r8, %rsi
    addq    %rdi, %rsi          # rsi = i*n + j

    vmovsd  (%r15,%rsi,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0   # acc = alpha * B(i,j)

    movq    %r13, %rdx
    imulq   %rbx, %rdx              # i*m
    leaq    1(%r13), %r9

.Lk_loop:
    cmpq    %rbx, %r9
    jge     .Lk_done

    leaq    (%rdx,%r9), %rax
    vmovsd  (%r12,%rax,8), %xmm1    # A(k,i)

    movq    %r9, %rcx
    imulq   %r8, %rcx
    addq    %rdi, %rcx
    vmovsd  (%r15,%rcx,8), %xmm2    # B(k, j)

    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += A*B

    incq    %r9
    jmp     .Lk_loop

.Lk_done:
    vmovsd  %xmm0, (%r15,%rsi,8)

    incq    %rdi
    jmp     .Lscalar_col_loop

.Lrow_done:
    testq   %r13, %r13
    jg      .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    .cfi_def_cfa 7, 8
    ret
    .cfi_endproc

    .section .note.GNU-stack,"",@progbits
