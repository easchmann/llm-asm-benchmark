    .file "gemm.S"
    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
# rcx=C, r8=A, r9=B
#
# Register allocation (callee-saved, preserved via push/pop):
#   r12 = ni, r13 = nj, r14 = nk, r15 = C, rbp = A, rbx = B
#
# Algorithm:
#   1. C[:] *= beta
#   2. for i, for k: a = alpha*A[i][k]
#        for j: C[i][j] += a * B[k][j]     (SSE2, 2 doubles per step)

gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # C
    mov %r8,  %rbp          # A
    mov %r9,  %rbx          # B

    # ---- Step 1: C *= beta ----
    mov %r12, %rax
    imul %r13, %rax         # rax = ni*nj
    mov %r15, %rcx          # rcx = pointer into C
scale_loop:
    test %rax, %rax
    jz scale_done
    movsd (%rcx), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx)
    add $8, %rcx
    dec %rax
    jmp scale_loop
scale_done:

    # ---- Step 2: C += alpha * A * B ----
    xor %r8, %r8            # i = 0
i_loop:
    cmp %r12, %r8
    jge main_done

    # rsi = &A[i][0] = A + i*nk
    mov %r8, %rax
    imul %r14, %rax
    lea (%rbp,%rax,8), %rsi

    # rdi = &C[i][0] = C + i*nj
    mov %r8, %rax
    imul %r13, %rax
    lea (%r15,%rax,8), %rdi

    xor %r9, %r9            # k = 0
k_loop:
    cmp %r14, %r9
    jge k_done

    # xmm2 = {alpha*A[i][k], alpha*A[i][k]}
    movsd (%rsi,%r9,8), %xmm2
    mulsd %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    # rdx = &B[k][0] = B + k*nj
    mov %r9, %rax
    imul %r13, %rax
    lea (%rbx,%rax,8), %rdx

    xor %r10, %r10          # j = 0
j_vec:
    lea 2(%r10), %rax
    cmp %r13, %rax
    jg j_tail               # if j+2 > nj, handle remainder
    movupd (%rdx,%r10,8), %xmm3
    mulpd %xmm2, %xmm3
    movupd (%rdi,%r10,8), %xmm4
    addpd %xmm3, %xmm4
    movupd %xmm4, (%rdi,%r10,8)
    add $2, %r10
    jmp j_vec

j_tail:
    cmp %r13, %r10
    jge j_done
    movsd (%rdx,%r10,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%rdi,%r10,8), %xmm3
    movsd %xmm3, (%rdi,%r10,8)
    inc %r10
    jmp j_tail
j_done:

    inc %r9
    jmp k_loop
k_done:

    inc %r8
    jmp i_loop

main_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
