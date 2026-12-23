    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#         double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl,
#   xmm0 = alpha, xmm1 = beta,
#   r8 = tmp, r9 = A, 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load extra pointers (B, C, D)
    movq    16(%rbp), %r10   # B
    movq    24(%rbp), %r11   # C
    movq    32(%rbp), %rbx   # D

    # We'll compute tmp = alpha * A * B  (ni x nj)
    # Then D = tmp * C + beta * D

    # Preserve some sizes
    movq    %rdi, %r12       # ni
    movq    %rsi, %r13       # nj
    movq    %rdx, %r14       # nk
    movq    %rcx, %r15       # nl

    # scalar constant for beta (duplicate into xmm1)
    # vector of four doubles from scalar
    vmovddup %xmm1, %xmm1    # we will use this later

    # ================== Compute tmp = alpha * A * B =====================
    # We'll do triple loop: for i in [0,ni), j in [0,nj), k in [0,nk)
    # tmp[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j]

    xorl    %eax, %eax       # i = 0
.L_i_loop_tmp:
    cmpq    %r12, %rax
    jge     .L_tmp_done

    xorl    %ecx, %ecx       # j = 0
.L_j_loop_tmp:
    cmpq    %r13, %rcx
    jge     .L_i_next_tmp

    # zero the accumulators for this (i,j) -- use vector
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = 0.0 vector (2 doubles)
    # but we may need to accumulate scalar per element; we'll do unrolled scalar loop for simplicity

    # address of tmp[i*nj + j]
    movq    %rax, %rdx
    imulq   %r13, %rdx       # i*nj
    addq    %rcx, %rdx       # +j
    leaq    (%r8,%rdx,8), %rdx   # &tmp[i*nj+j]

    # address of A[i*nk]
    movq    %rax, %rsi
    imulq   %r14, %rsi       # i*nk
    leaq    (%r9,%rsi,8), %rsi   # &A[i*nk]

    # address of B[k*nj] for k=0
    # we'll iterate over k with loop

    xorl    %edi, %edi       # k = 0
    vxorpd  %xmm2, %xmm2, %xmm2   # scalar accumulator = 0.0
.L_k_loop_tmp:
    cmpq    %r14, %rdi
    jge     .L_store_tmp

    # load A[i*nk + k]
    movsd   (%rsi,%rdi,8), %xmm3   # xmm3 = A[i*nk+k]
    vfmadd231sd (%r10,%rdi,8), %xmm3, %xmm2   # xmm2 += A[i*nk+k] * B[k*nj] ? Wait: B[k*nj] is element B[k*nj + j]
    # Actually need B[k*nj + j] -> not k*nj. Let's fix:

    # B is row-major nk x nj, so B[k*nj + j]
    movq    %rdi, %r8copy
    # better: compute properly

    # Let's redo the inner loop correctly:
    # For k = 0..nk-1:
    #   tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj + j]
    # We'll accumulate in xmm2.

    # load A element:
    movsd   (%rsi,%rdi,8), %xmm4
    # address of B[k*nj + j] = B + (k*nj + j)*8
    movq    %rdi, %rax2
    imulq   %r13, %rax2      # k*nj
    addq    %rcx, %rax2      # +j
    movsd   (%r10,%rax2,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm2   # xmm2 += xmm4*xmm5

    incq    %rdi
    jmp     .L_k_loop_tmp

.L_store_tmp:
    # multiply by alpha
    vmulsd  %xmm0, %xmm2, %xmm2   # tmp value = alpha * sum
    movsd   %xmm2, (%rdx)          # store

    incq    %rcx
    jmp     .L_j_loop_tmp

.L_i_next_tmp:
    incq    %rax
    jmp     .L_i_loop_tmp

.L_tmp_done:

    # ================== Compute D = tmp * C + beta * D ==================
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # D[i*nl + l] += tmp[i*nj + p] * C[p*nl + l] , for p=0..nj-1

    xorl    %eax, %eax       # i = 0
.L_i_loop_D:
    cmpq    %r12, %rax
    jge     .L_done

    xorl    %ecx, %ecx       # l = 0
.L_l_loop_D:
    cmpq    %r15, %rcx
    jge     .L_i_next_D

    # compute D[i*nl + l]
    movq    %rax, %rdx
    imulq   %r15, %rdx       # i*nl
    addq    %rcx, %rdx       # +l
    leaq    (%rbx,%rdx,8), %rdx   # &D[i*nl+l]

    # start with beta * D[i*nl+l]
    movsd   (%rdx), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6

    # tmp[i*nj] start
    movq    %rax, %rsi
    imulq   %r13, %rsi       # i*nj
    leaq    (%r8,%rsi,8), %rsi   # &tmp[i*nj]

    xorl    %edi, %edi       # p = 0
.L_p_loop_D:
    cmpq    %r13, %rdi
    jge     .L_store_D

    # load tmp[i*nj+p]
    movsd   (%rsi,%rdi,8), %xmm7
    # load C[p*nl + l]
    movq    %rdi, %rax3
    imulq   %r15, %rax3      # p*nl
    addq    %rcx, %rax3      # +l
    movsd   (%r11,%rax3,8), %xmm8

    vfmadd231sd %xmm7, %xmm8, %xmm6   # xmm6 += tmp*C

    incq    %rdi
    jmp     .L_p_loop_D

.L_store_D:
    movsd   %xmm6, (%rdx)

    incq    %rcx
    jmp     .L_l_loop_D

.L_i_next_D:
    incq    %rax
    jmp     .L_i_loop_D

.L_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm2, .-mm2
