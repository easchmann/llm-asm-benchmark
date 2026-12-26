    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
    #           rcx=C, r8=A, r9=B

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store original arguments
    movq    %rdi, %r12             # ni
    movq    %rsi, %r13             # nj
    movq    %rdx, %r14             # nk
    movq    %rcx, %r15             # C base pointer
    movq    %r8, %rbx              # A base pointer
    movq    %r9, %r11              # B base pointer

    # Store alpha and beta
    movsd   %xmm0, -8(%rsp)        # alpha
    movsd   %xmm1, -16(%rsp)       # beta

    # Loop over i
    xorq    %rdi, %rdi             # i = 0
.Li_loop:
    cmpq    %r12, %rdi
    jge     .Ldone

    # Compute C row offset = i * nj
    movq    %rdi, %rax
    imulq   %r13, %rax             # i * nj
    leaq    (%r15, %rax, 8), %r10  # C_row = C + i*nj*8

    # Scale C[i][j] by beta
    movsd   -16(%rsp), %xmm4       # beta
    xorq    %rcx, %rcx             # j = 0
.Lbeta_j_loop:
    cmpq    %r13, %rcx
    jge     .Lbeta_done

    movsd   (%r10, %rcx, 8), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, (%r10, %rcx, 8)

    incq    %rcx
    jmp     .Lbeta_j_loop
.Lbeta_done:

    # Second loop: for k
    xorq    %rdx, %rdx             # k = 0
.Lk_loop:
    cmpq    %r14, %rdx
    jge     .Lk_done

    # Compute A[i][k] = A[i*nk + k]
    movq    %rdi, %rax
    imulq   %r14, %rax             # i * nk
    addq    %rdx, %rax             # i*nk + k
    movsd   (%rbx, %rax, 8), %xmm0 # a_ik
    movsd   -8(%rsp), %xmm5        # alpha
    mulsd   %xmm5, %xmm0           # alpha * a_ik

    # B[k][j] row start = k * nj
    movq    %rdx, %rax
    imulq   %r13, %rax             # k * nj

    # for j
    xorq    %rcx, %rcx             # j = 0
.Lj_loop:
    cmpq    %r13, %rcx
    jge     .Lj_done

    # B[k][j] = B[rax + rcx]
    movsd   (%r11, %rax, 8), %xmm1 # B[k*nj]
    mulsd   %xmm0, %xmm1           # alpha*a_ik*b
    movsd   (%r10, %rcx, 8), %xmm2 # C[i][j]
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10, %rcx, 8)

    incq    %rax                   # move to next B element
    incq    %rcx
    jmp     .Lj_loop
.Lj_done:

    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    # Next i
    incq    %rdi
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
