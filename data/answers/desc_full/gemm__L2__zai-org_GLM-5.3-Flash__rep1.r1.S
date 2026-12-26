# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha*A*B + beta*C, row-major, System V AMD64, GNU as / AT&T syntax.
#
# Strategy: for each row i of C:
#   1) scale the C row by beta                (C[i][:] *= beta)
#   2) for each k: C[i][:] += (alpha*A[i][k]) * B[k][:]
# B rows are contiguous, so memory traffic streams through B once per
# output row. Vector chunks of 4 doubles (one ymm register), scalar tail.
#
# Register usage:
#   rdi = row counter (i)                r8  = B base pointer
#   rbx = base of current C row          r9  = walking pointer into C row
#   r10 = base of current A row          r11 = base of current B row (k)
#   r12 = nj                             r13 = nk
#   rsi, rdx, rcx = loop counters / temporaries
#   ymm15 = beta broadcast,  ymm2 = alpha*A[i][k] broadcast
#   0(%rsp) = alpha, 8(%rsp) = alpha*A[i][k] temp, 16(%rsp) = beta

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %r12
    push    %r13
    sub     $32, %rsp              # 3 spill slots, keeps rsp 16-byte aligned

    # ---- save scalars / broadcast beta ----
    movsd   %xmm0, 0(%rsp)         # alpha
    movsd   %xmm1, 16(%rsp)        # beta
    vbroadcastsd 16(%rsp), %ymm15  # ymm15 = {beta x4}

    # ---- set up pointers / counters ----
    mov     %rsi, %r12             # nj
    mov     %rdx, %r13             # nk
    mov     %rcx, %rbx             # C row base pointer
    mov     %r8,  %r10             # A row base pointer (A[i][0])
    mov     %r9,  %r8              # r8 = B base pointer

.Li_loop:                          # ---- one output row i ----
    # ---------- step 1: C[i][:] *= beta ----------
    mov     %rbx, %r9              # walk pointer = C row base
    mov     %r12, %rdx             # remaining columns
.Lscale_vec:
    cmp     $4, %rdx
    jl      .Lscale_tail
    vmulpd  (%r9), %ymm15, %ymm0   # C[i][j..j+3] * beta
    vmovupd %ymm0, (%r9)
    add     $32, %r9
    sub     $4, %rdx
    jmp     .Lscale_vec
.Lscale_tail:
    test    %rdx, %rdx
    jz      .Lk_init
.Lscale_rem:
    movsd   (%r9), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, (%r9)
    add     $8, %r9
    dec     %rdx
    jnz     .Lscale_rem

    # ---------- step 2: accumulate alpha*A[i][k]*B[k][:] ----------
.Lk_init:
    xor     %ecx, %ecx             # k = 0
    mov     %r8,  %r11             # B row pointer = B[k*nj]

.Lk_loop:
    mov     %rbx, %r9              # reset C walk pointer to row start
    movsd   (%r10,%rcx,8), %xmm1   # A[i][k]
    mulsd   0(%rsp), %xmm1         # alpha * A[i][k]
    movsd   %xmm1, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm2    # ymm2 = {alpha*A[i][k] x4}

    mov     %r12, %rsi             # remaining columns

.Lj_vec:
    cmp     $4, %rsi
    jl      .Lj_tail
    vmulpd  (%r11), %ymm2, %ymm3   # alpha*A[i][k] * B[k][j..j+3]
    vaddpd  (%r9), %ymm3, %ymm4    # += C[i][j..j+3]
    vmovupd %ymm4, (%r9)
    add     $32, %r9
    add     $32, %r11
    sub     $4, %rsi
    jmp     .Lj_vec

.Lj_tail:
    test    %rsi, %rsi
    jz      .Lnext_k
.Ltail_loop:
    movsd   (%r11), %xmm3          # B[k][j]
    mulsd   %xmm2, %xmm3           # * alpha*A[i][k]
    addsd   (%r9), %xmm3           # += C[i][j]
    movsd   %xmm3, (%r9)
    add     $8, %r9
    add     $8, %r11
    dec     %rsi
    jnz     .Ltail_loop

.Lnext_k:
    lea     (%r11,%r12,8), %r11    # next B row (B[k+1])
    inc     %rcx
    cmp     %r13, %rcx
    jl      .Lk_loop

    # ---------- advance to next output row ----------
    lea     (%r10,%r13,8), %r10    # next A row
    lea     (%rbx,%r12,8), %rbx    # next C row
    dec     %rdi
    jnz     .Li_loop

    add     $32, %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gemm, .-gemm
