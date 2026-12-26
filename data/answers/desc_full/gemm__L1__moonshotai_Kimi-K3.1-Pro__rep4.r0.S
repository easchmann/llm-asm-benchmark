    .text
    .p2align 4
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments:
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

    vbroadcastsd %xmm0, %ymm15       # alpha in all four lanes
    vbroadcastsd %xmm1, %ymm14       # beta in all four lanes

    movq    %rsi, %rbx
    shlq    $3, %rbx                 # row size of B and C, in bytes
    movq    %rdx, %rbp
    shlq    $3, %rbp                 # row size of A, in bytes

    movq    %rcx, %r12               # current row of C
    movq    %r8, %r13                # current row of A
    movq    %rdi, %r14               # rows remaining

.Lrow_loop:
    # Scale the current row of C by beta.
    movq    %r12, %rax
    movq    %rsi, %r10

.Lscale_vector_loop:
    cmpq    $4, %r10
    jb      .Lscale_tail

    vmovupd (%rax), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    addq    $32, %rax
    subq    $4, %r10
    jmp     .Lscale_vector_loop

.Lscale_tail:
    testq   %r10, %r10
    jz      .Lscale_done

.Lscale_scalar_loop:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    addq    $8, %rax
    decq    %r10
    jnz     .Lscale_scalar_loop

.Lscale_done:
    movq    %rdx, %r15               # k values remaining
    movq    %r9, %r11                # current row of B
    movq    %r13, %r10               # current element of A

.Lk_loop:
    # Form alpha * A[i][k], replicated in four lanes.
    vbroadcastsd (%r10), %ymm13
    vmulpd  %ymm15, %ymm13, %ymm13

    movq    %r12, %rax               # current C row
    movq    %r11, %rcx               # current B row
    movq    %rsi, %rdi               # columns remaining

.Linner_vector_loop:
    cmpq    $4, %rdi
    jb      .Linner_tail

    vmovupd (%rcx), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0     # (alpha * A[i][k]) * B[k][j]
    vmovupd (%rax), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)

    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %rdi
    jmp     .Linner_vector_loop

.Linner_tail:
    testq   %rdi, %rdi
    jz      .Linner_done

.Linner_scalar_loop:
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdi
    jnz     .Linner_scalar_loop

.Linner_done:
    addq    $8, %r10                 # next A[i][k]
    addq    %rbx, %r11               # next row of B
    decq    %r15
    jnz     .Lk_loop

    addq    %rbx, %r12               # next row of C
    addq    %rbp, %r13               # next row of A
    decq    %r14
    jnz     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
