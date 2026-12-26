    .text
    .globl gemm
    .type  gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
#
# C = alpha * (A*B) + beta * C   (row-major, ni x nj result)

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # r12 = ni
    mov     %rsi, %r13          # r13 = nj
    mov     %rdx, %r14          # r14 = nk
    mov     %rcx, %r15          # r15 = C
    mov     %r8,  %rbx          # rbx = A
    mov     %r9,  %rbp          # rbp = B

    # ---- Step 1: C *= beta over all ni*nj contiguous elements ----
    mov     %r12, %rax
    imul    %r13, %rax          # rax = total = ni*nj
    unpcklpd %xmm1, %xmm1       # xmm1 = {beta, beta}
    xor     %r10d, %r10d        # index

.Lbeta_vec:
    lea     2(%r10), %r11
    cmp     %rax, %r11
    ja      .Lbeta_tail         # if index+2 > total, finish with scalar
    movupd  (%r15,%r10,8), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%r15,%r10,8)
    add     $2, %r10
    jmp     .Lbeta_vec

.Lbeta_tail:
    cmp     %rax, %r10
    jae     .Lbeta_done
    movsd   (%r15,%r10,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r15,%r10,8)
    inc     %r10
    jmp     .Lbeta_tail

.Lbeta_done:

    # ---- Step 2: C += alpha * A * B ----
    xor     %r8d, %r8d          # i = 0

.Li_loop:
    cmp     %r12, %r8
    jge     .Ldone

    # rdi = &C[i][0] = C + i*nj
    mov     %r8, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %rdi

    # rsi = &A[i][0] = A + i*nk
    mov     %r8, %rax
    imul    %r14, %rax
    lea     (%rbx,%rax,8), %rsi

    xor     %r9d, %r9d          # k = 0

.Lk_loop:
    cmp     %r14, %r9
    jge     .Lk_done

    # xmm2 = {a, a} where a = alpha * A[i][k]
    movsd   (%rsi,%r9,8), %xmm2
    mulsd   %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    # rdx = &B[k][0] = B + k*nj
    mov     %r9, %rax
    imul    %r13, %rax
    lea     (%rbp,%rax,8), %rdx

    xor     %r10d, %r10d        # j = 0

.Lj_vec:
    lea     2(%r10), %r11
    cmp     %r13, %r11
    ja      .Lj_tail
    movupd  (%rdx,%r10,8), %xmm3    # B[k][j..j+1]
    mulpd   %xmm2, %xmm3            # * a
    movupd  (%rdi,%r10,8), %xmm4    # C[i][j..j+1]
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%rdi,%r10,8)
    add     $2, %r10
    jmp     .Lj_vec

.Lj_tail:
    cmp     %r13, %r10
    jae     .Lj_done
    movsd   (%rdx,%r10,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%rdi,%r10,8), %xmm3
    movsd   %xmm3, (%rdi,%r10,8)
    inc     %r10
    jmp     .Lj_tail

.Lj_done:
    inc     %r9
    jmp     .Lk_loop

.Lk_done:
    inc     %r8
    jmp     .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
