    .globl mm2
    .text

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)

mm2:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Args on stack:
    # +80: tmp, +88: A, +96: B, +104: C, +112: D
    # We'll store alpha, beta and use scratch space starting at +120

    movsd   %xmm0, 120(%rsp)   # alpha
    movsd   %xmm1, 128(%rsp)   # beta

    movq    80(%rsp),  %r15   # r15 = tmp
    movq    88(%rsp),  %r14   # r14 = A
    movq    96(%rsp),  %r13   # r13 = B
    movq    104(%rsp), %r12   # r12 = C
    movq    112(%rsp), %r11   # r11 = D
    movq    %rdi, %r10        # r10 = ni
    movq    %rsi, %rbx        # rbx = nj
    movq    %rdx, %r9         # r9  = nk
    movq    %rcx, %r8         # r8  = nl

    # Loop variables on stack:
    # +136: i
    # +144: j
    # +152: k
    # +160: l (for second matmul)
    # +168: (scratch)

    # ============ Step 1: tmp = A * B ============

    movq    $0, 136(%rsp)     # i = 0
.L1_i:
    movq    136(%rsp), %rax   # rax = i
    cmpq    %r10, %rax
    jge     .L1_done

    movq    $0, 144(%rsp)     # j = 0
.L1_j:
    movq    144(%rsp), %rcx   # rcx = j
    cmpq    %rbx, %rcx
    jge     .L1_next_i

    # Compute tmp[i*nj + j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    xorpd   %xmm0, %xmm0

    movq    $0, 152(%rsp)     # k = 0
.L1_k:
    movq    152(%rsp), %r11   # r11 = k
    cmpq    %r9, %r11
    jge     .L1_k_done

    # a_idx = i*nk + k
    imulq   %r9, %rax         # rax = i*nk (rax was i)
    addq    %r11, %rax        # rax = i*nk + k
    leaq    (%r14, %rax, 8), %rax   # rax = &A[i*nk+k]

    # b_idx = k*nj + j
    imulq   %rbx, %r11        # r11 = k*nj
    addq    %rcx, %r11        # r11 = k*nj + j
    leaq    (%r13, %r11, 8), %r11   # r11 = &B[k*nj+j]

    # sum += A[idx] * B[idx]
    movsd   (%rax), %xmm1
    movsd   (%r11), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    # k++
    addq    $1, 152(%rsp)
    jmp     .L1_k

.L1_k_done:
    # Store to tmp[i*nj + j]
    # tmp_idx = i*nj + j
    movq    136(%rsp), %rax   # rax = i
    imulq   %rbx, %rax        # rax = i*nj
    addq    %rcx, %rax        # rax = i*nj + j
    leaq    (%r15, %rax, 8), %rax   # rax = &tmp[i*nj+j]
    movsd   %xmm0, (%rax)

    # j++
    addq    $1, 144(%rsp)
    jmp     .L1_j

.L1_next_i:
    # i++
    addq    $1, 136(%rsp)
    jmp     .L1_i

.L1_done:
    # ============ Step 2: D = beta*D + alpha*(tmp * C) ============
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    # D[i*nl+l] = beta*D[i*nl+l] + alpha * sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l]

    movq    $0, 136(%rsp)     # i = 0
.L2_i:
    movq    136(%rsp), %rax   # rax = i
    cmpq    %r10, %rax
    jge     .L2_done

    movq    $0, 160(%rsp)     # l = 0
.L2_l:
    movq    160(%rsp), %rcx   # rcx = l
    cmpq    %r8, %rcx
    jge     .L2_next_i

    # sum = 0
    xorpd   %xmm0, %xmm0

    movq    $0, 144(%rsp)     # j = 0
.L2_j:
    movq    144(%rsp), %r11   # r11 = j
    cmpq    %rbx, %r11
    jge     .L2_j_done

    # tmp_idx = i*nj + j
    imulq   %rbx, %rax        # rax = i*nj (rax was i)
    addq    %r11, %rax        # rax = i*nj + j
    leaq    (%r15, %rax, 8), %rax   # rax = &tmp[i*nj+j]

    # c_idx = j*nl + l
    imulq   %r8, %r11         # r11 = j*nl
    addq    %rcx, %r11        # r11 = j*nl + l
    leaq    (%r12, %r11, 8), %r11   # r11 = &C[j*nl+l]

    # sum += tmp[idx] * C[idx]
    movsd   (%rax), %xmm1
    movsd   (%r11), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    # j++
    addq    $1, 144(%rsp)
    jmp     .L2_j

.L2_j_done:
    # D[i*nl+l] = beta*D[i*nl+l] + alpha*sum
    # d_idx = i*nl + l
    movq    136(%rsp), %rax   # rax = i
    imulq   %r8, %rax         # rax = i*nl
    addq    %rcx, %rax        # rax = i*nl + l
    leaq    (%r11, %rax, 8), %rax   # rax = &D[i*nl+l]

    movsd   (%rax), %xmm1     # xmm1 = D[i*nl+l]
    movsd   128(%rsp), %xmm2  # xmm2 = beta
    mulsd   %xmm2, %xmm1      # xmm1 = beta*D
    movsd   120(%rsp), %xmm2  # xmm2 = alpha
    mulsd   %xmm0, %xmm2      # xmm2 = alpha*sum
    addsd   %xmm2, %xmm1      # xmm1 = beta*D + alpha*sum
    movsd   %xmm1, (%rax)     # D[i*nl+l] = xmm1

    # l++
    addq    $1, 160(%rsp)
    jmp     .L2_l

.L2_next_i:
    addq    $1, 136(%rsp)
    jmp     .L2_i

.L2_done:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
