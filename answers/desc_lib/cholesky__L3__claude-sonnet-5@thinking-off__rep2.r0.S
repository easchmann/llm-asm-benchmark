/* call-id: 182108 */
.text
.globl cholesky
.type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # A base

    testq   %r15, %r15
    jle     .Lret_zero        # n<=0 shouldn't happen but guard

    xorq    %r12, %r12        # i = 0

.Lrow_loop:
    cmpq    %r15, %r12
    jge     .Lsuccess

    xorq    %r13, %r13        # j = 0

.Lcol_loop:
    cmpq    %r12, %r13
    jg      .Lrow_done        # j > i -> done with row

    # compute sum = A[i*n+j]
    movq    %r12, %rax
    imulq   %r15, %rax
    addq    %r13, %rax        # idx_ij = i*n+j
    leaq    (%r14,%rax,8), %rbp   # address of A[i*n+j]
    movsd   (%rbp), %xmm0     # sum

    # k loop: k=0..j-1
    xorq    %rbx, %rbx        # k = 0

    # addresses:
    # L[i*n+k] : base_i + k, base_i = i*n
    # L[j*n+k] : base_j + k, base_j = j*n
    movq    %r12, %r8
    imulq   %r15, %r8         # r8 = i*n
    movq    %r13, %r9
    imulq   %r15, %r9         # r9 = j*n

.Lk_loop:
    cmpq    %r13, %rbx
    jge     .Lk_done

    movq    %r8, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm1   # L[i*n+k]

    movq    %r9, %rax
    addq    %rbx, %rax
    movsd   (%r14,%rax,8), %xmm2   # L[j*n+k]

    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0

    incq    %rbx
    jmp     .Lk_loop

.Lk_done:
    # now sum is in xmm0
    cmpq    %r12, %r13
    jne     .Loff_diag

    # diagonal case: j == i
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm0      # compare sum to 0
    jbe     .Lnot_pd          # if sum <= 0 -> fail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rbp)
    jmp     .Lcol_next

.Loff_diag:
    # L[i*n+j] = sum / L[j*n+j]
    movq    %r9, %rax
    addq    %r13, %rax        # j*n+j
    movsd   (%r14,%rax,8), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbp)

.Lcol_next:
    incq    %r13
    jmp     .Lcol_loop

.Lrow_done:
    incq    %r12
    jmp     .Lrow_loop

.Lnot_pd:
    # return i+1
    movq    %r12, %rax
    incq    %rax
    jmp     .Lepilogue

.Lsuccess:
    xorq    %rax, %rax
    jmp     .Lepilogue

.Lret_zero:
    xorq    %rax, %rax

.Lepilogue:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size cholesky, .-cholesky
