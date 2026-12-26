# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64 ABI:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

.text
.globl syrk
.type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    subq    $32, %rsp
    movsd   %xmm0, (%rsp)       # alpha at rsp+0
    movsd   %xmm1, 8(%rsp)      # beta at rsp+8

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    testq   %r12, %r12
    je      .Lend
    testq   %r13, %r13
    je      .Lend

    xorl    %eax, %eax          # i = 0
.Li_loop:
    # rax = i
    # Step 1: Scale C[i*n .. i*n+i] by beta
    movq    %r12, %rcx
    imulq   %rax, %rcx          # rcx = i * n
    leaq    (%r14, %rcx, 8), %rcx  # rcx = &C[i*n]

    leaq    (%rax, 1), %rdi     # rdi = i + 1
    movsd   8(%rsp), %xmm1      # xmm1 = beta

    testq   %rdi, %rdi
    je      .Lscale_done
.Lscale_loop:
    movsd   (%rcx), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rdi
    jne     .Lscale_loop
.Lscale_done:

    # Step 2: k loop
    xorl    %ecx, %ecx          # k = 0
.Lk_loop:
    # a_ik = A[i*m + k]
    movq    %r13, %rdi
    imulq   %rax, %rdi          # rdi = i * m
    addq    %rcx, %rdi          # rdi = i * m + k
    movsd   (%r15, %rdi, 8), %xmm2  # xmm2 = a_ik

    # c_base = &C[i*n]
    movq    %r12, %rdi
    imulq   %rax, %rdi          # rdi = i * n
    leaq    (%r14, %rdi, 8), %rdi  # rdi = &C[i*n]

    movsd   (%rsp), %xmm3       # xmm3 = alpha

    # j loop
    xorl    %edx, %edx          # j = 0
    leaq    (%rax, 1), %r8      # r8 = i + 1
    testq   %r8, %r8
    je      .Lnext_k
.Lj_loop:
    # C[i*n + j]
    leaq    (%rdi, %rdx, 8), %rsi
    movsd   (%rsi), %xmm4

    # A[j*m + k]
    movq    %r13, %r9
    imulq   %rdx, %r9
    addq    %rcx, %r9
    movsd   (%r15, %r9, 8), %xmm5

    # contribution = alpha * a_ik * A[j*m+k]
    # Save a_ik before clobbering
    movapd  %xmm2, %xmm6        # save a_ik in xmm6
    mulsd   %xmm5, %xmm2        # xmm2 = a_ik * A[j*m+k]
    mulsd   %xmm2, %xmm3        # xmm3 = alpha * a_ik * A[j*m+k]

    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rsi)

    # Restore for next iteration
    movapd  %xmm6, %xmm2        # restore a_ik
    movsd   (%rsp), %xmm3       # reload alpha

    incq    %rdx
    cmpq    %r8, %rdx
    jl      .Lj_loop

.Lnext_k:
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lk_loop

    incq    %rax
    cmpq    %r12, %rax
    jl      .Li_loop

.Lend:
    addq    $32, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
