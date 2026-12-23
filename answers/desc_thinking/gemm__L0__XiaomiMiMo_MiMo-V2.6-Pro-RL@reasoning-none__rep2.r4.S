# ---------------------------------------------------------------------------
#  gemm: C = alpha * A * B + beta * C   (row-major, ni x nk * nk x nj -> ni x nj)
#
#  System V AMD64:
#    ni=%rdi  nj=%rsi  nk=%rdx  alpha=%xmm0  beta=%xmm1  C=%rcx  A=%r8  B=%r9
# ---------------------------------------------------------------------------

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx           # %rbx = ni
    movq    %rsi, %r12           # %r12 = nj
    movq    %rdx, %r13           # %r13 = nk
    movq    %rcx, %r14           # %r14 = C base
    movq    %r8,  %r15           # %r15 = A base

    pushq   %r9                  # save B base at -48(%rbp)

    movsd   .L_one(%rip), %xmm7  # xmm7 = 1.0

    xorq    %rdi, %rdi           # i = 0

.Louter_i:
    cmpq    %rbx, %rdi
    jge     .Ldone

    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %rsi   # %rsi = &C[i][0]

    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r10   # %r10 = &A[i][0]

    # ---- Step 1: C[i][:] *= beta  (skipped when beta == 1) ----
    ucomisd %xmm7, %xmm1
    je      .Lbeta_done

    xorq    %rax, %rax
.Lbeta_j:
    cmpq    %r12, %rax
    jge     .Lbeta_done
    movsd   (%rsi, %rax, 8), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, (%rsi, %rax, 8)
    incq    %rax
    jmp     .Lbeta_j

.Lbeta_done:

    # ---- Step 2: C[i][:] += alpha * A[i][k] * B[k][:] ----
    movq    -48(%rbp), %r11        # %r11 = B base
    xorq    %r8, %r8               # k = 0
.Lk_loop:
    cmpq    %r13, %r8
    jge     .Lk_done

    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r11, %rax, 8), %r9   # %r9 = &B[k][0]

    movsd   (%r10, %r8, 8), %xmm13
    mulsd   %xmm0, %xmm13          # coeff = alpha * A[i][k]

    xorq    %rax, %rax             # j = 0
.Lj_loop:
    cmpq    %r12, %rax
    jge     .Lj_done
    movsd   (%r9,  %rax, 8), %xmm11
    mulsd   %xmm13, %xmm11
    movsd   (%rsi, %rax, 8), %xmm10
    addsd   %xmm11, %xmm10
    movsd   %xmm10, (%rsi, %rax, 8)
    incq    %rax
    jmp     .Lj_loop

.Lj_done:
    incq    %r8
    jmp     .Lk_loop

.Lk_done:
    incq    %rdi
    jmp     .Louter_i

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .section .rodata
    .align 8
.L_one:
    .double 1.0

    .text
    .size gemm, .-gemm
