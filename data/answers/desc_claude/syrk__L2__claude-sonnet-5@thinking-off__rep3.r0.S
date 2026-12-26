# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# For each row i (0..n-1), for each column j (0..i):
#   dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
#   C[i*n+j] = alpha*dot + beta*C[i*n+j]

.globl syrk
.type syrk,@function

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Save args
    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # m
    movq    %rdx, %r12         # C
    movq    %rcx, %r13         # A

    # Save alpha/beta as scalars broadcast into xmm regs
    movsd   %xmm0, %xmm14      # alpha scalar
    movsd   %xmm1, %xmm15      # beta scalar

    xorq    %r10, %r10         # i = 0

.row_loop:
    cmpq    %r8, %r10
    jge     .done

    # rowA_i = A + i*m*8
    movq    %r10, %rax
    imulq   %r9, %rax
    leaq    (%r13,%rax,8), %r14   # r14 = &A[i*m]

    # rowC_i = C + i*n*8
    movq    %r10, %rax
    imulq   %r8, %rax
    leaq    (%r12,%rax,8), %rbp   # rbp = &C[i*n]

    xorq    %r11, %r11         # j = 0

.col_loop:
    cmpq    %r10, %r11
    jg      .col_done          # j > i -> done with this row

    # rowA_j = A + j*m*8
    movq    %r11, %rax
    imulq   %r9, %rax
    leaq    (%r13,%rax,8), %rbx   # rbx = &A[j*m]

    # compute dot product of A[i*m..], A[j*m..] over m elements
    xorq    %rcx, %rcx         # k = 0 (reuse rcx, A ptr saved in r13)
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator (4 doubles)
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r9, %rdx
    andq    $-8, %rdx          # rdx = m rounded down to multiple of 8

.dot_vec_loop:
    cmpq    %rdx, %rcx
    jge     .dot_vec_done

    vmovupd (%r14,%rcx,8), %ymm4
    vmovupd (%rbx,%rcx,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2

    vmovupd 32(%r14,%rcx,8), %ymm6
    vmovupd 32(%rbx,%rcx,8), %ymm7
    vfmadd231pd %ymm6, %ymm7, %ymm3

    addq    $8, %rcx
    jmp     .dot_vec_loop

.dot_vec_done:
    vaddpd  %ymm3, %ymm2, %ymm2
    # horizontal sum of ymm2 into scalar xmm2
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum

.dot_scalar_loop:
    cmpq    %r9, %rcx
    jge     .dot_scalar_done

    movsd   (%r14,%rcx,8), %xmm9
    movsd   (%rbx,%rcx,8), %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm2

    incq    %rcx
    jmp     .dot_scalar_loop

.dot_scalar_done:
    # xmm2 now holds dot product
    # result = alpha*dot + beta*C[i*n+j]
    movsd   %xmm2, %xmm11
    mulsd   %xmm14, %xmm11       # alpha*dot

    movsd   (%rbp,%r11,8), %xmm12  # C[i*n+j]
    mulsd   %xmm15, %xmm12        # beta*C[i*n+j]

    addsd   %xmm12, %xmm11
    movsd   %xmm11, (%rbp,%r11,8)

    incq    %r11
    jmp     .col_loop

.col_done:
    incq    %r10
    jmp     .row_loop

.done:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

.size syrk, .-syrk
