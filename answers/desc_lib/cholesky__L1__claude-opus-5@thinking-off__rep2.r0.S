    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n, rsi = A

cholesky:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Lok                    # n <= 0 -> return 0

    movq    %rdi, %r8               # r8 = n
    movq    %rsi, %r9               # r9 = A
    leaq    0(,%r8,8), %r10         # r10 = n*8 = row stride in bytes

    xorq    %r11, %r11              # r11 = j = 0

#======================================================================
# Column loop
#======================================================================
.Lcol_loop:
    # rowj = A + j*n   (pointer to row j, element 0)
    movq    %r11, %rax
    imulq   %r10, %rax              # j * (n*8)
    leaq    (%r9,%rax), %r12        # r12 = &A[j][0]

    #------------------------------------------------------------------
    # d = A[j][j] - sum_{k<j} A[j][k]^2
    #------------------------------------------------------------------
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator

    xorq    %rcx, %rcx              # k = 0
    movq    %r11, %rdx              # limit = j
    subq    $4, %rdx                # limit-4 for 4-wide loop
    jl      .Ldiag_tail

.Ldiag_v4:
    vmovupd (%r12,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jle     .Ldiag_v4

.Ldiag_tail:
    cmpq    %r11, %rcx
    jge     .Ldiag_reduce
.Ldiag_s1:
    vmovsd  (%r12,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r11, %rcx
    jl      .Ldiag_s1

.Ldiag_reduce:
    # horizontal add ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = sum

    # d = A[j][j] - sum
    vmovsd  (%r12,%r11,8), %xmm4    # A[j][j]
    vsubsd  %xmm0, %xmm4, %xmm4     # d

    # if (!(d > 0)) return j+1
    vxorpd  %xmm5, %xmm5, %xmm5
    vcomisd %xmm5, %xmm4            # compare d with 0
    jbe     .Lfail                  # handles d<=0, and NaN (PF/CF set)

    vsqrtsd %xmm4, %xmm4, %xmm4     # L_jj = sqrt(d)
    vmovsd  %xmm4, (%r12,%r11,8)    # store A[j][j]

    # reciprocal-free: we will divide. Keep divisor in xmm15.
    vmovapd %xmm4, %xmm15

    #------------------------------------------------------------------
    # Rows i = j+1 .. n-1
    #------------------------------------------------------------------
    leaq    1(%r11), %r13           # i = j+1
    cmpq    %r8, %r13
    jge     .Lnext_col

    # rowi pointer = A + i*n*8
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%r9,%rax), %r14        # r14 = &A[i][0]

.Lrow_loop:
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar acc
    vxorpd  %ymm1, %ymm1, %ymm1     # vector acc

    xorq    %rcx, %rcx              # k = 0
    movq    %r11, %rdx
    subq    $4, %rdx
    jl      .Lrow_tail

.Lrow_v4:
    vmovupd (%r14,%rcx,8), %ymm2    # A[i][k..k+3]
    vmovupd (%r12,%rcx,8), %ymm3    # A[j][k..k+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jle     .Lrow_v4

.Lrow_tail:
    cmpq    %r11, %rcx
    jge     .Lrow_reduce
.Lrow_s1:
    vmovsd  (%r14,%rcx,8), %xmm2
    vmovsd  (%r12,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r11, %rcx
    jl      .Lrow_s1

.Lrow_reduce:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # dot product

    vmovsd  (%r14,%r11,8), %xmm4    # A[i][j]
    vsubsd  %xmm0, %xmm4, %xmm4
    vdivsd  %xmm15, %xmm4, %xmm4    # / L_jj
    vmovsd  %xmm4, (%r14,%r11,8)

    addq    %r10, %r14              # next row
    incq    %r13
    cmpq    %r8, %r13
    jl      .Lrow_loop

.Lnext_col:
    incq    %r11
    cmpq    %r8, %r11
    jl      .Lcol_loop

.Lok:
    xorl    %eax, %eax
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lfail:
    leaq    1(%r11), %rax           # return j+1
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
