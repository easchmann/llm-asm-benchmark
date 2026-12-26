# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha*A*B + beta*C, row-major, System V AMD64, GNU as / AT&T syntax.
#
# Strategy: for each row i of C:
#   1) scale the C row by beta                     (C[i][:] *= beta)
#   2) for each k: C[i][:] += (alpha*A[i][k]) * B[k][:]
# B rows are contiguous; chunk of 4 doubles (one ymm register), scalar tail.
#
# Register usage:
#   rdi = remaining output rows          r8  = B base pointer (const)
#   rbx = base of current A row          r9  = walking pointer
#   r12 = nj                             r13 = nk
#   r14 = base of current C row          rcx = k
#   ymm15 = beta broadcast,  ymm13 = alpha*A[i][k] broadcast
#   0(%rsp) = alpha, 8(%rsp) = beta, 16(%rsp) = alpha*A[i][k] scratch

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    sub     $32, %rsp

    # ---- save scalars / broadcast beta ----
    movsd   %xmm0, (%rsp)              # alpha
    movsd   %xmm1, 8(%rsp)             # beta
    vbroadcastsd 8(%rsp), %ymm15       # ymm15 = {beta x4}

    # ---- set up pointers / counters ----
    mov     %rsi, %r12             # nj
    mov     %rdx, %r13             # nk
    mov     %rcx, %r14             # C base pointer
    mov     %r8,  %rbx             # A base pointer
    mov     %r9,  %r8              # r8 = B base pointer

.Li_loop:                          # ---- one output row i ----
    # ---------- step 1: C[i][:] *= beta ----------
    mov     %r14, %r9              # walk pointer = C row base
    mov     %r12, %rsi             # remaining columns
.Lscale_vec:
    cmp     $4, %rsi
    jl      .Lscale_tail
    vmovupd (%r9), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0   # C[i][j..j+3] * beta
    vmovupd %ymm0, (%r9)
    add     $32, %r9
    sub     $4, %rsi
    jmp     .Lscale_vec
.Lscale_tail:
    test    %rsi, %rsi
    jz      .Lk_init
.Lscale_rem:
    movsd   (%r9), %xmm0
    mulsd   8(%rsp), %xmm0         # * beta
    movsd   %xmm0, (%r9)
    add     $8, %r9
    dec     %rsi
    jnz     .Lscale_rem

    # ---------- step 2: accumulate alpha*A[i][k]*B[k][:] ----------
.Lk_init:
    xor     %ecx, %ecx             # k = 0

.Lk_loop:
    movsd   (%rbx,%rcx,8), %xmm1   # A[i][k]
    mulsd   (%rsp), %xmm1          # alpha * A[i][k]
    movsd   %xmm1, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm13   # ymm13 = {alpha*A[i][k] x4}

    mov     %rcx, %rax
    imul    %r12, %rax             # k*nj
    lea     (%r8,%rax,8), %r11     # r11 = &B[k][0] (recomputed each k)
    mov     %r14, %r9              # reset C walk pointer to row start
    mov     %r12, %rsi             # remaining columns

.Lj_vec:
    cmp     $4, %rsi
    jl      .Lj_tail
    vmovupd (%r11), %ymm2           # B[k][j..j+3]
    vmulpd  %ymm13, %ymm2, %ymm2    # * alpha*A[i][k]
    vmovupd (%r9), %ymm3            # C[i][j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    add     $32, %r9
    add     $32, %r11
    sub     $4, %rsi
    jmp     .Lj_vec

.Lj_tail:
    test    %rsi, %rsi
    jz      .Lk_next
.Ltail_loop:
    movsd   (%r11), %xmm2          # B[k][j]
    mulsd   %xmm13, %xmm2          # * alpha*A[i][k]
    addsd   (%r9), %xmm2           # += C[i][j]
    movsd   %xmm2, (%r9)
    add     $8, %r9
    add     $8, %r11
    dec     %rsi
    jnz     .Ltail_loop

.Lk_next:
    inc     %rcx
    cmp     %r13, %rcx
    jl      .Lk_loop

    # ---------- advance to next output row ----------
    lea     (%rbx,%r13,8), %rbx    # next A row (A[i+1][0])
    lea     (%r14,%r12,8), %r14    # next C row (C[i+1][0])
    dec     %rdi
    jnz     .Li_loop

    add     $32, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gemm, .-gemm
