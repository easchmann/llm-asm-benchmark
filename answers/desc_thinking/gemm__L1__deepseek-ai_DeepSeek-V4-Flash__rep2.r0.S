    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# Arguments:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp           # align stack

    # Store alpha and beta in registers (using xmm6/xmm7, safe)
    vmovsd %xmm0, %xmm6
    vmovsd %xmm1, %xmm7

    # Loop variables:
    # r10 = i (0..ni-1)
    # r11 = j (0..nj-1)
    # r12 = k (0..nk-1)
    movq  %rdi, %r10         # i = 0
    xorl  %r10d, %r10d

.Li_loop:
    cmpq  %rdi, %r10
    jge   .Ldone

    # Compute row offset for C and A
    movq  %r10, %rax
    imulq %rsi, %rax         # rax = i * nj
    leaq  (%rcx, %rax, 8), %r13   # r13 = &C[i][0]
    movq  %r10, %rax
    imulq %rdx, %rax         # rax = i * nk
    leaq  (%r8, %rax, 8), %r14    # r14 = &A[i][0]

    # Step 1: C[i][j] = beta * C[i][j]   (for all j)
    xorl  %r11d, %r11d
.Lbeta_loop:
    cmpq  %rsi, %r11
    jge   .Lbeta_done
    vmovsd (%r13, %r11, 8), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r13, %r11, 8)
    incq  %r11
    jmp   .Lbeta_loop
.Lbeta_done:

    # Step 2: for k=0..nk-1
    xorl  %r12d, %r12d
.Lk_loop:
    cmpq  %rdx, %r12
    jge   .Lk_done

    # Load scalar a = alpha * A[i][k]
    vmovsd (%r14, %r12, 8), %xmm0   # A[i][k]
    vmulsd %xmm6, %xmm0, %xmm0       # alpha * A[i][k]
    vmovddup %xmm0, %xmm4           # broadcast to all lanes

    # Compute B row offset: B + k*nj
    movq  %r12, %rax
    imulq %rsi, %rax
    leaq  (%r9, %rax, 8), %r15      # &B[k][0]

    # j=0..nj-1: C[i][j] += alpha*A[i][k] * B[k][j]
    xorl  %r11d, %r11d
.Lj_loop:
    cmpq  %rsi, %r11
    jge   .Lj_done

    vmovsd (%r15, %r11, 8), %xmm0   # B[k][j]
    vmulsd %xmm4, %xmm0, %xmm0       # * alpha*A[i][k]
    vmovsd (%r13, %r11, 8), %xmm1   # C[i][j]
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r13, %r11, 8)   # store

    incq  %r11
    jmp   .Lj_loop
.Lj_done:

    incq  %r12
    jmp   .Lk_loop
.Lk_done:

    incq  %r10
    jmp   .Li_loop

.Ldone:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size gemm, .-gemm
