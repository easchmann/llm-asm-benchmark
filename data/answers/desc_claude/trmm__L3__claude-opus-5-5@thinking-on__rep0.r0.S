    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm15          # alpha broadcast

    leaq    (,%rsi,8), %r12             # r12 = n*8 (row stride of B)
    leaq    (,%rdi,8), %r13             # r13 = m*8 (row stride of A)
    movq    %rsi, %r15
    andq    $-4, %r15                   # r15 = n rounded down to multiple of 4
    leaq    8(%r13), %rbx               # rbx = m*8 + 8 (diagonal step)

    leaq    (%rdx,%r13), %r14           # r14 = &A[1*m + 0]
    xorq    %r8, %r8                    # i = 0

.Li_loop:
    leaq    1(%r8), %r10                # k = i+1
    leaq    (%rcx,%r12), %r11           # r11 = &B[k][0]
    movq    %r14, %rax                  # rax = &A[k*m + i]

.Lk_loop:
    cmpq    %rdi, %r10
    jge     .Lk_done

    vbroadcastsd (%rax), %ymm1          # a = A[k][i]

    xorq    %r9, %r9                    # j = 0
    cmpq    %r15, %r9
    jge     .Lj_tail_check
.Lj_vec:
    vmovupd (%r11,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rcx,%r9,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r9,8)
    addq    $4, %r9
    cmpq    %r15, %r9
    jl      .Lj_vec
.Lj_tail_check:
    cmpq    %rsi, %r9
    jge     .Lj_done
.Lj_tail:
    vmovsd  (%r11,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%r9,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rsi, %r9
    jl      .Lj_tail
.Lj_done:
    addq    %r12, %r11                  # next row of B
    addq    %r13, %rax                  # next row of A (same column i)
    incq    %r10
    jmp     .Lk_loop

.Lk_done:
    # scale row i by alpha
    xorq    %r9, %r9
    cmpq    %r15, %r9
    jge     .Ls_tail_check
.Ls_vec:
    vmulpd  (%rcx,%r9,8), %ymm15, %ymm2
    vmovupd %ymm2, (%rcx,%r9,8)
    addq    $4, %r9
    cmpq    %r15, %r9
    jl      .Ls_vec
.Ls_tail_check:
    cmpq    %rsi, %r9
    jge     .Ls_done
.Ls_tail:
    vmovsd  (%rcx,%r9,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rsi, %r9
    jl      .Ls_tail
.Ls_done:
    addq    %r12, %rcx                  # next row i of B
    addq    %rbx, %r14                  # &A[(i+2)*m + (i+1)]
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
