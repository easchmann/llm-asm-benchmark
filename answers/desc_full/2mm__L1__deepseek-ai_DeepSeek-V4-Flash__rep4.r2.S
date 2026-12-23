        .text
        .globl  mm2
        .type   mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
# System V AMD64: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
# r8=tmp, r9=A, stack: 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        # Save parameters
        movq    %rdi, -24(%rbp)     # ni
        movq    %rsi, -32(%rbp)     # nj
        movq    %rdx, %r14          # nk
        movq    %rcx, %r15          # nl
        movsd   %xmm0, -8(%rbp)     # alpha
        movsd   %xmm1, -16(%rbp)    # beta
        movq    %r8, %rbx           # tmp
        movq    %r9, %r12           # A
        movq    16(%rbp), %r13      # B
        movq    24(%rbp), %r9       # C
        movq    32(%rbp), %r11      # D

        # First phase: tmp = alpha * A * B
        movq    -24(%rbp), %rsi     # i = 0
        xorl    %esi, %esi
.L_i_loop1:
        cmpq    -24(%rbp), %rsi
        jge     .L_end_i_loop1

        xorl    %edi, %edi          # j = 0
.L_j_loop1:
        cmpq    -32(%rbp), %rdi
        jge     .L_end_j_loop1

        # Compute tmp[i*nj+j] = alpha * sum_k A[i*nk+k]*B[k*nj+j]
        xorpd   %xmm2, %xmm2        # sum = 0.0
        xorl    %ecx, %ecx          # k = 0
.L_k_loop1:
        cmpq    %r14, %rcx
        jge     .L_end_k_loop1

        # Load A[i*nk+k]
        movq    %rsi, %rax
        imulq   %r14, %rax
        addq    %rcx, %rax
        movsd   (%r12,%rax,8), %xmm3

        # Load B[k*nj+j]
        movq    %rcx, %rax
        imulq   -32(%rbp), %rax
        addq    %rdi, %rax
        movsd   (%r13,%rax,8), %xmm4

        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm2
        incq    %rcx
        jmp     .L_k_loop1
.L_end_k_loop1:

        mulsd   -8(%rbp), %xmm2     # multiply by alpha

        # Store to tmp[i*nj+j]
        movq    %rsi, %rax
        imulq   -32(%rbp), %rax
        addq    %rdi, %rax
        leaq    (%rbx,%rax,8), %rcx
        movsd   %xmm2, (%rcx)

        incq    %rdi
        jmp     .L_j_loop1
.L_end_j_loop1:
        incq    %rsi
        jmp     .L_i_loop1
.L_end_i_loop1:

        # Second phase: D = beta*D + tmp*C
        # tmp is ni x nj, C is nj x nl, D is ni x nl
        xorl    %esi, %esi          # i = 0
.L_i_loop2:
        cmpq    -24(%rbp), %rsi
        jge     .L_end_i_loop2

        xorl    %edi, %edi          # j = 0
.L_j_loop2:
        cmpq    %r15, %rdi
        jge     .L_end_j_loop2

        # Compute sum_k tmp[i*nj+k] * C[k*nl+j]
        xorpd   %xmm2, %xmm2        # sum = 0.0
        xorl    %ecx, %ecx          # k = 0
.L_k_loop2:
        cmpq    -32(%rbp), %rcx     # k < nj
        jge     .L_end_k_loop2

        # Load tmp[i*nj+k]
        movq    %rsi, %rax
        imulq   -32(%rbp), %rax
        addq    %rcx, %rax
        movsd   (%rbx,%rax,8), %xmm3

        # Load C[k*nl+j]
        movq    %rcx, %rax
        imulq   %r15, %rax
        addq    %rdi, %rax
        movsd   (%r9,%rax,8), %xmm4

        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm2
        incq    %rcx
        jmp     .L_k_loop2
.L_end_k_loop2:

        # Compute D[i*nl+j] = beta*D[i*nl+j] + sum
        movq    %rsi, %rax
        imulq   %r15, %rax
        addq    %rdi, %rax
        movsd   (%r11,%rax,8), %xmm3
        mulsd   -16(%rbp), %xmm3    # beta * D
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%r11,%rax,8)

        incq    %rdi
        jmp     .L_j_loop2
.L_end_j_loop2:
        incq    %rsi
        jmp     .L_i_loop2
.L_end_i_loop2:

        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm2, .-mm2
