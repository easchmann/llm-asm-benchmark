    .text
    .globl gemm
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B

gemm:
    # Save callee-saved registers we plan to use
    push   %rbp
    mov    %rsp, %rbp
    sub    $128, %rsp        # allocate stack space

    # Save parameters
    mov    %rdi, -8(%rbp)     # ni
    mov    %rsi, -16(%rbp)    # nj
    mov    %rdx, -24(%rbp)    # nk
    movsd  %xmm0, -32(%rbp)   # alpha
    movsd  %xmm1, -40(%rbp)   # beta
    mov    %rcx, -48(%rbp)    # C
    mov    %r8, -56(%rbp)     # A
    mov    %r9, -64(%rbp)     # B

    # Use only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11)
    # and xmm registers for computation

    # i loop counter stored on stack
    movq   $0, -72(%rbp)      # i = 0
.Li_loop:
    movq   -72(%rbp), %rax
    movq   -8(%rbp), %rcx     # ni
    cmp    %rax, %rcx         # ni - i
    jle    .Ldone

    # Get C row pointer
    movq   -72(%rbp), %rax    # i
    movq   -16(%rbp), %rcx    # nj
    imul   %rcx, %rax         # i*nj
    movq   -48(%rbp), %rsi    # C
    lea    (%rsi,%rax,8), %r10   # r10 = &C[i][0]

    # Scale C row by beta
    movsd  -40(%rbp), %xmm7   # beta
    xor    %r11, %r11         # j = 0
.Lbeta_loop:
    movq   -16(%rbp), %rax    # nj
    cmp    %rax, %r11
    jge    .Lbeta_done
    movsd  (%r10,%r11,8), %xmm0
    mulsd  %xmm7, %xmm0
    movsd  %xmm0, (%r10,%r11,8)
    inc    %r11
    jmp    .Lbeta_loop
.Lbeta_done:

    # Get A row pointer
    movq   -72(%rbp), %rax    # i
    movq   -24(%rbp), %rcx    # nk
    imul   %rcx, %rax         # i*nk
    movq   -56(%rbp), %rsi    # A
    lea    (%rsi,%rax,8), %r11   # r11 = &A[i][0]

    # k loop
    xor    %r8d, %r8d         # k = 0
.Lk_loop:
    movq   -24(%rbp), %rax    # nk
    cmp    %rax, %r8
    jge    .Lk_done

    movsd  (%r11,%r8,8), %xmm6
    mulsd  -32(%rbp), %xmm6   # alpha * a_ik

    # B[k][0] pointer
    movq   %r8, %rax
    imul   -16(%rbp), %rax    # k*nj
    movq   -64(%rbp), %rcx
    lea    (%rcx,%rax,8), %r9     # r9 = &B[k][0]

    # j loop
    xor    %rdx, %rdx         # j = 0
.Lj_loop:
    movq   -16(%rbp), %rax    # nj
    cmp    %rax, %rdx
    jge    .Lj_done

    movsd  (%r9,%rdx,8), %xmm0
    mulsd  %xmm6, %xmm0
    movsd  (%r10,%rdx,8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r10,%rdx,8)

    inc    %rdx
    jmp    .Lj_loop
.Lj_done:

    inc    %r8
    jmp    .Lk_loop
.Lk_done:

    incq   -72(%rbp)          # i++
    jmp    .Li_loop
.Ldone:
    # Restore stack and return
    mov    %rbp, %rsp
    pop    %rbp
    ret
