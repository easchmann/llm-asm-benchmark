    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (System V):
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r10               # ni
    movq    %rsi, %r11               # nj
    movq    %rdx, %r12               # nk
    vmovsd  %xmm0, %xmm8             # alpha
    vmovsd  %xmm1, %xmm9             # beta

    xorq    %r13, %r13               # i = 0
.Li_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    # C row pointer: C + i*nj
    movq    %r11, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%rcx,%rax), %r14

    # A row pointer: A + i*nk
    movq    %r12, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %r15

    xorq    %rbx, %rbx               # j = 0
.Lj_loop:
    cmpq    %r11, %rbx
    jge     .Lj_done

    # acc = beta * C[i][j]
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r14,%rax), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0

    # inner loop over k
    xorq    %rdx, %rdx               # k = 0
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    # A[i][k] = r15 + k*8
    movq    %rdx, %rax
    shlq    $3, %rax
    vmovsd  (%r15,%rax), %xmm2

    # B[k][j] = r9 + (k*nj + j)*8
    movq    %rdx, %rax
    imulq   %r11, %rax
    addq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r9,%rax), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    # multiply by alpha and store
    vmulsd  %xmm8, %xmm0, %xmm0
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  %xmm0, (%r14,%rax)

    incq    %rbx
    jmp     .Lj_loop
.Lj_done:
    incq    %r13
    jmp     .Li_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
