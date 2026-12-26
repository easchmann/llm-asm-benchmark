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

    # Load B, C, D from stack (after rbp push, stack args start at 16(%rbp))
    mov    16(%rbp), %rax      # B
    mov    %rax, -40(%rbp)
    mov    24(%rbp), %rax      # C
    mov    %rax, -48(%rbp)
    mov    32(%rbp), %rax      # D
    mov    %rax, -56(%rbp)

    # ---- Step 1: tmp = alpha * A * B  (ni x nj)
    mov    -8(%rbp), %r10      # ni
    mov    -16(%rbp), %r11     # nj
    mov    -24(%rbp), %r12     # nk
    mov    %r8, %r13           # tmp ptr
    mov    %r9, %r14           # A ptr
    mov    -40(%rbp), %r15     # B ptr

    # Scale alpha across all elements
    vbroadcastsd %xmm0, %ymm15  # ymm15 = alpha replicated

    # For each i in 0..ni-1
    xor    %rbx, %rbx          # i = 0
.L_i_loop:
    cmp    %r10, %rbx
    jge    .L_done_tmp

    # For each j in 0..nj-1
    xor    %r9, %r9            # j = 0
.L_j_loop:
    cmp    %r11, %r9
    jge    .L_next_i

    # Compute tmp[i*nj + j] = sum over k: alpha * A[i*nk+k] * B[k*nj+j]
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0.0
    xor    %rdx, %rdx          # k = 0

.L_k_loop:
    cmp    %r12, %rdx
    jge    .L_store_tmp

    # Load A[i*nk+k]
    mov    %rbx, %rax
    imul   %r12, %rax
    add    %rdx, %rax          # index = i*nk + k
    vmovsd (%r14,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = A[i,k]

    # Load B[k*nj+j]
    mov    %rdx, %rax
    imul   %r11, %rax
    add    %r9, %rax           # index = k*nj + j
    vmovsd (%r15,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = B[k,j]

    vmulpd %ymm2, %ymm1, %ymm1  # A[i,k]*B[k,j]
    vaddpd %ymm1, %ymm0, %ymm0

    inc    %rdx
    jmp    .L_k_loop

.L_store_tmp:
    # Scale by alpha (ymm15 broadcast)
    vmulpd %ymm15, %ymm0, %ymm0
    # Store single to tmp[i*nj+j]
    mov    %rbx, %rax
    imul   %r11, %rax
    add    %r9, %rax
    vmovsd %xmm0, (%r13,%rax,8)

    inc    %r9
    jmp    .L_j_loop
.L_next_i:
    inc    %rbx
    jmp    .L_i_loop
.L_done_tmp:

    # ---- Step 2: D = beta*D + tmp * C   (ni x nl)
    mov    -8(%rbp), %r10      # ni
    mov    -32(%rbp), %r11     # nl
    mov    -16(%rbp), %r12     # nj (rows of tmp)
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
    vmovsd (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # C[j*nl + l]
    mov    %rdx, %rax
    imul   %r11, %rax
    add    %rbx, %rax
    vmovsd (%r14,%rax,8), %xmm2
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
    vmovsd (%r15,%rax,8), %xmm3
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
