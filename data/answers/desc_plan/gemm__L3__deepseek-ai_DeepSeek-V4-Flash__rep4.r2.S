    .text
    .globl gemm

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
# rcx=C, r8=A, r9=B

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    movq    %rdi, %r12       # ni
    movq    %rsi, %r13       # nj
    movq    %rdx, %r14       # nk
    movsd   %xmm0, 24(%rsp)  # alpha
    movsd   %xmm1, 32(%rsp)  # beta

    # Save base pointers
    movq    %rcx, %rbp       # C base
    movq    %r8, 16(%rsp)    # A base
    movq    %r9, 8(%rsp)     # B base

    xorq    %rbx, %rbx       # i = 0

outer_loop:
    cmpq    %r12, %rbx
    jge     done

    # Compute C_row = C + i*nj
    movq    %rbp, %rcx
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax,8), %rcx

    # Compute A_row = A + i*nk
    movq    16(%rsp), %r8
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r8,%rax,8), %r8

    xorq    %rsi, %rsi       # j = 0

middle_j:
    # Check if we can process 4 columns at once
    leaq    4(%rsi), %rax
    cmpq    %r13, %rax
    jg      scalar_tail

    # Vectorized block: accumulate ymm2 for C[i][j..j+3]
    vxorps  %ymm2, %ymm2, %ymm2
    xorq    %r10, %r10       # k = 0

vec_k_loop:
    cmpq    %r14, %r10
    jge     vec_k_done

    # a = A_row[k]
    movsd   (%r8,%r10,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # load B[k*nj + j .. j+3]
    movq    8(%rsp), %r11
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %r11
    vmovupd (%r11,%rsi,8), %ymm4

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    incq    %r10
    jmp     vec_k_loop

vec_k_done:
    # scale accumulator by alpha
    vbroadcastsd 24(%rsp), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2

    # load existing C[i][j..j+3], scale by beta, add
    vmovupd (%rcx,%rsi,8), %ymm4
    vbroadcastsd 32(%rsp), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # store back
    vmovupd %ymm2, (%rcx,%rsi,8)

    addq    $4, %rsi
    jmp     middle_j

scalar_tail:
    cmpq    %r13, %rsi
    jge     next_i

scalar_j_loop:
    xorpd   %xmm6, %xmm6
    xorq    %r10, %r10       # k = 0

scalar_k_loop:
    cmpq    %r14, %r10
    jge     scalar_k_done

    movsd   (%r8,%r10,8), %xmm3
    movq    8(%rsp), %r11
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %r11
    movsd   (%r11,%rsi,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm6

    incq    %r10
    jmp     scalar_k_loop

scalar_k_done:
    # C[i][j] = alpha*sum + beta*C[i][j]
    mulsd   24(%rsp), %xmm6
    movsd   (%rcx,%rsi,8), %xmm4
    mulsd   32(%rsp), %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rcx,%rsi,8)

    incq    %rsi
    cmpq    %r13, %rsi
    jl      scalar_j_loop

next_i:
    incq    %rbx
    jmp     outer_loop

done:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
