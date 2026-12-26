# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V x86-64 Linux:
#   rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, r8=A

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movq    %rdx, %r14      # r14 = C (base pointer)
    movq    %r8,  %r15      # r15 = A (base pointer)

    testq   %r12, %r12
    je      .Lret

    testq   %r13, %r13
    je      .Lbeta_only

    # Main: for i = 0..n-1
    xorl    %ebx, %ebx

.Li_loop:
    # r11 = i * n
    imulq   %r12, %rbx, %r11
    leaq    (%r14, %r11, 8), %r11    # r11 = &C[i][0]
    # row_end = &C[i][i+1]
    leaq    (%r11, %rbx, 8), %rcx
    addq    $8, %rcx                  # rcx = row_end

    # Scale C[i][0..i] by beta
    movq    %r11, %rax
.Lscale_loop:
    cmpq    %rcx, %rax
    je      .Lscale_done
    movsd   (%rax), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, (%rax)
    addq    $8, %rax
    jmp     .Lscale_loop
.Lscale_done:

    # k = 0..m-1
    xorl    %eax, %eax

.Lk_loop:
    cmpq    %r13, %rax
    jge     .Lk_done

    # Load A[i][k]
    # addr = r15 + (i*m + k) * 8
    imulq   %r13, %rbx, %rdx   # rdx = i*m
    addq    %rax, %rdx          # rdx = i*m + k
    leaq    (%r15, %rdx, 8), %rdx
    movsd   (%rdx), %xmm2       # xmm2 = A[i][k]

    mulsd   %xmm0, %xmm2        # xmm2 = alpha * A[i][k]

    # j = 0..i: C[i][j] += xmm2 * A[j][k]
    # C[i][j] is at r11 + j*8
    # A[j][k] is at r15 + (j*m + k)*8
    xorl    %edx, %edx          # edx = j

.Lj_loop:
    cmpq    %rbx, %rdx
    jge     .Lj_done

    # Compute &A[j][k]
    imulq   %r13, %rdx, %r10    # r10 = j*m
    addq    %rax, %r10           # r10 = j*m + k
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm3        # xmm3 = A[j][k]

    mulsd   %xmm2, %xmm3         # xmm3 = alpha * A[i][k] * A[j][k]
    
    # C[i][j] += xmm3
    movsd   (%r11, %rdx, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r11, %rdx, 8)

    incq    %rdx
    jmp     .Lj_loop
.Lj_done:

    incq    %rax
    jmp     .Lk_loop
.Lk_done:

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Li_loop
    jmp     .Lret

.Lbeta_only:
    xorl    %ebx, %ebx

.Lbeta_i_loop:
    imulq   %r12, %rbx, %r11
    leaq    (%r14, %r11, 8), %r11
    leaq    (%r11, %rbx, 8), %rcx
    addq    $8, %rcx
    movq    %r11, %rax
.Lbeta_scale_loop:
    cmpq    %rcx, %rax
    je      .Lbeta_scale_done
    movsd   (%rax), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, (%rax)
    addq    $8, %rax
    jmp     .Lbeta_scale_loop
.Lbeta_scale_done:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lbeta_i_loop
    jmp     .Lret

.Lret:
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk
