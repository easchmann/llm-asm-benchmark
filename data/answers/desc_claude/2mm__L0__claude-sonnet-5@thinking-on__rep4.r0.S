# mm2: tmp = alpha * A * B ; D = beta * D + tmp * C
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D   (at function entry)

    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Fetch stack-passed args before touching rsp.
    mov 8(%rsp), %rax      # B
    mov 16(%rsp), %r10     # C
    mov 24(%rsp), %r11     # D

    sub $72, %rsp

    # Local frame layout (offsets from current rsp):
    #  0: ni    8: nj   16: nk   24: nl
    # 32: tmp  40: A    48: B    56: C   64: D
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8, 32(%rsp)
    mov %r9, 40(%rsp)
    mov %rax, 48(%rsp)
    mov %r10, 56(%rsp)
    mov %r11, 64(%rsp)

    # xmm0 = alpha, xmm1 = beta kept live for the whole function.

    # ---------------------------------------------------------
    # First loop nest: tmp[i*nj+j] = sum_k alpha*A[i*nk+k]*B[k*nj+j]
    # ---------------------------------------------------------
    xor %r9, %r9            # i = 0
.L1_i:
    mov 0(%rsp), %rax
    cmp %rax, %r9
    jge .L1_i_end

    xor %r10, %r10          # j = 0
.L1_j:
    mov 8(%rsp), %rax
    cmp %rax, %r10
    jge .L1_j_end

    # address of tmp[i*nj+j] -> r11
    mov %r9, %rax
    imul 8(%rsp), %rax      # i*nj
    add %r10, %rax          # i*nj+j
    mov 32(%rsp), %rcx      # tmp base
    lea (%rcx,%rax,8), %r11

    xorpd %xmm2, %xmm2      # sum = 0.0

    xor %rcx, %rcx          # k = 0
.L1_k:
    mov 16(%rsp), %rax
    cmp %rax, %rcx
    jge .L1_k_end

    # A[i*nk+k]
    mov %r9, %rax
    imul 16(%rsp), %rax     # i*nk
    add %rcx, %rax          # i*nk+k
    mov 40(%rsp), %rdx      # A base
    movsd (%rdx,%rax,8), %xmm3

    # B[k*nj+j]
    mov %rcx, %rax
    imul 8(%rsp), %rax      # k*nj
    add %r10, %rax          # k*nj+j
    mov 48(%rsp), %rdx      # B base
    movsd (%rdx,%rax,8), %xmm4

    mulsd %xmm0, %xmm3      # alpha * A
    mulsd %xmm4, %xmm3      # * B
    addsd %xmm3, %xmm2      # sum += ...

    inc %rcx
    jmp .L1_k
.L1_k_end:
    movsd %xmm2, (%r11)

    inc %r10
    jmp .L1_j
.L1_j_end:

    inc %r9
    jmp .L1_i
.L1_i_end:

    # ---------------------------------------------------------
    # Second loop nest:
    # D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j]
    # ---------------------------------------------------------
    xor %r9, %r9            # i = 0
.L2_i:
    mov 0(%rsp), %rax
    cmp %rax, %r9
    jge .L2_i_end

    xor %r10, %r10          # j = 0
.L2_j:
    mov 24(%rsp), %rax
    cmp %rax, %r10
    jge .L2_j_end

    # address of D[i*nl+j] -> r11
    mov %r9, %rax
    imul 24(%rsp), %rax     # i*nl
    add %r10, %rax          # i*nl+j
    mov 64(%rsp), %rdx      # D base
    lea (%rdx,%rax,8), %r11

    movsd (%r11), %xmm2
    mulsd %xmm1, %xmm2      # D *= beta

    xor %rcx, %rcx          # k = 0
.L2_k:
    mov 8(%rsp), %rax
    cmp %rax, %rcx
    jge .L2_k_end

    # tmp[i*nj+k]
    mov %r9, %rax
    imul 8(%rsp), %rax      # i*nj
    add %rcx, %rax          # i*nj+k
    mov 32(%rsp), %rdx      # tmp base
    movsd (%rdx,%rax,8), %xmm3

    # C[k*nl+j]
    mov %rcx, %rax
    imul 24(%rsp), %rax     # k*nl
    add %r10, %rax          # k*nl+j
    mov 56(%rsp), %rdx      # C base
    movsd (%rdx,%rax,8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %rcx
    jmp .L2_k
.L2_k_end:
    movsd %xmm2, (%r11)

    inc %r10
    jmp .L2_j
.L2_j_end:

    inc %r9
    jmp .L2_i
.L2_i_end:

    add $72, %rsp
    ret

    .size mm2, .-mm2
