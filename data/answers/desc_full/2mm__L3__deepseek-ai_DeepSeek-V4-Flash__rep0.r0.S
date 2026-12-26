    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Function: mm2(long ni, long nj, long nk, long nl,
    #               double alpha, double beta,
    #               double *tmp, const double *A, const double *B,
    #               const double *C, double *D)
    #
    # Arguments (System V AMD64):
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   rcx = nl
    #   xmm0 = alpha
    #   xmm1 = beta
    #   r8  = tmp
    #   r9  = A
    #   stack: B  = 8(%rsp)
    #          C  = 16(%rsp)
    #          D  = 24(%rsp)

    push   %rbp
    mov    %rsp, %rbp
    sub    $64, %rsp
    mov    %rdi, -8(%rbp)      # ni
    mov    %rsi, -16(%rbp)     # nj
    mov    %rdx, -24(%rbp)     # nk
    mov    %rcx, -32(%rbp)     # nl

    # Load B, C, D (simplify later)
    mov    16(%rbp), %rax      # B (after rbp push, offset: 8*2)
    mov    %rax, -40(%rbp)
    mov    24(%rbp), %rax
    mov    %rax, -48(%rbp)
    mov    32(%rbp), %rax
    mov    %rax, -56(%rbp)

    # ---- Step 1: tmp = alpha * A * B  (ni x nj)
    mov    -8(%rbp), %r10      # ni
    mov    -16(%rbp), %r11     # nj
    mov    -24(%rbp), %r12     # nk
    mov    %r8, %r13           # tmp ptr
    mov    8(%rbp), %r14       # A ptr (was in r9)

    # Scale alpha across all elements
    movsd  %xmm0, -64(%rbp)    # store alpha as double
    vbroadcastsd -64(%rbp), %ymm15   # ymm15 = alpha replicated

    # For each i in 0..ni-1
    xor    %r15, %r15          # i = 0
.L_i_loop:
    cmp    %r10, %r15
    jge    .L_done_tmp

    # For each j in 0..nj-1
    xor    %rbx, %rbx          # j = 0
.L_j_loop:
    cmp    %r11, %rbx
    jge    .L_next_i

    # Compute tmp[i*nj + j] = sum over k: alpha * A[i*nk+k] * B[k*nj+j]
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0.0
    xor    %rdx, %rdx          # k = 0

.L_k_loop:
    cmp    %r12, %rdx
    jge    .L_store_tmp

    # Load A[i*nk+k] and B[k*nj+j]
    mov    %r15, %rax
    imul   %r12, %rax
    add    %rdx, %rax          # index = i*nk + k
    mov    (%r14,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = A[i,k]

    mov    %rdx, %rax
    imul   %r11, %rax
    add    %rbx, %rax          # index = k*nj + j
    mov    (%r8,%rax,8), %xmm2  # NOTE: Use B here! (temporarily)
    # Actually we need B pointer — but it's at -40(%rbp)
    mov    -40(%rbp), %rcx
    mov    (%rcx,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = B[k,j]

    vmulpd %ymm2, %ymm1, %ymm1  # A[i,k]*B[k,j]
    vaddpd %ymm1, %ymm0, %ymm0

    inc    %rdx
    jmp    .L_k_loop

.L_store_tmp:
    # Scale by alpha (ymm15 broadcast)
    vmulpd %ymm15, %ymm0, %ymm0
    # Store single to tmp[i*nj+j]
    mov    %r15, %rax
    imul   %r11, %rax
    add    %rbx, %rax
    vmovsd %xmm0, (%r13,%rax,8)

    inc    %rbx
    jmp    .L_j_loop
.L_next_i:
    inc    %r15
    jmp    .L_i_loop
.L_done_tmp:

    # ---- Step 2: D = beta*D + tmp * C   (ni x nl)
    mov    -8(%rbp), %r10      # ni
    mov    -32(%rbp), %r11     # nl
    mov    -16(%rbp), %r12     # nj (rows of tmp)
    mov    -40(%rbp), %r14     # B not needed now, C = -48(%rbp)
    mov    -48(%rbp), %r14     # C
    mov    -56(%rbp), %r15     # D

    vbroadcastsd %xmm1, %ymm14   # beta broadcast

    # Loop over i
    xor    %r13, %r13          # i = 0
.L_i2:
    cmp    %r10, %r13
    jge    .L_finish

    # Loop over l
    xor    %rbx, %rbx          # l = 0
.L_l2:
    cmp    %r11, %rbx
    jge    .L_next_i2

    # Compute sum_j tmp[i*nj+j] * C[j*nl+l]
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %rdx, %rdx          # j = 0

.L_j2:
    cmp    %r12, %rdx
    jge    .L_update_D

    # tmp[i*nj + j]
    mov    %r13, %rax
    imul   %r12, %rax
    add    %rdx, %rax
    mov    (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # C[j*nl + l]
    mov    %rdx, %rax
    imul   %r11, %rax
    add    %rbx, %rax
    mov    (%r14,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    inc    %rdx
    jmp    .L_j2

.L_update_D:
    # Load D[i*nl + l]
    mov    %r13, %rax
    imul   %r11, %rax
    add    %rbx, %rax
    mov    (%r15,%rax,8), %xmm3
    # scale beta
    vmulpd %ymm14, %ymm3, %ymm3
    # add tmp*C (in ymm0)
    vaddpd %ymm3, %ymm0, %ymm0
    vmovsd %xmm0, (%r15,%rax,8)

    inc    %rbx
    jmp    .L_l2
.L_next_i2:
    inc    %r13
    jmp    .L_i2
.L_finish:

    vzeroupper
    leave
    ret
    .size mm2, .-mm2
