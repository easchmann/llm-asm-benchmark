.file "gemm.s"
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64:
#   rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
#   rcx=C   r8=A    r9=B

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    mov %rcx, %r15        # r15 = C
    mov %r8,  %rbx        # rbx = A
    mov %r9,  %r11        # r11 = B
                          # xmm0 = alpha, xmm1 = beta

    # B column stride = nj * 8
    mov %r13, %r10
    shl $3, %r10

    xor %rax, %rax        # i = 0
.Li_loop:
    cmp %r12, %rax        # i vs ni
    jge .done

    # r8 = &A[i][0]
    mov %rax, %r8
    imul %r14, %r8
    shl $3, %r8
    lea (%rbx, %r8), %r8

    # rcx = &C[i][0]
    mov %rax, %rcx
    imul %r13, %rcx
    shl $3, %rcx
    lea (%r15, %rcx), %rcx

    xor %rdx, %rdx        # j = 0
.Lj_loop:
    cmp %r13, %rdx        # j vs nj
    jge .next_i

    # r9 = &B[0][j]
    mov %rdx, %r9
    shl $3, %r9
    lea (%r11, %r9), %r9

    # Dot product of A[i,:] and B[:,j]
    xorpd %xmm2, %xmm2
    mov %r8, %rsi
    xor %rdi, %rdi        # k = 0

.Lk_loop:
    cmp %r14, %rdi        # k vs nk
    jge .end_k

    movsd (%rsi), %xmm3
    movsd (%r9),  %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    addq $8, %rsi
    addq %r10, %r9
    incq %rdi
    jmp .Lk_loop

.end_k:
    # C[i][j] = alpha * dot + beta * C[i][j]
    mulsd %xmm0, %xmm2
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rcx)

    addq $8, %rcx
    incq %rdx
    jmp .Lj_loop

.next_i:
    incq %rax
    jmp .Li_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemm, .-gemm
