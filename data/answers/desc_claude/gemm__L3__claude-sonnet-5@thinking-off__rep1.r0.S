# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# C[i*nj + j] = beta*C[i*nj+j] + alpha * sum_k A[i*nk+k]*B[k*nj+j]
#
# Strategy: for each i:
#   1) scale row C[i,:] by beta
#   2) for each k: broadcast alpha*A[i,k], fma into C[i,:] += (alpha*A[i,k]) * B[k,:]
#
# Vectorized with AVX (4 doubles per iteration), with scalar tail.

    .text
    .globl gemm
    .type gemm,@function

gemm:
    # Save callee-saved registers we need
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save args into stable registers
    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # C
    movq    %r8,  %r14      # A
    movq    %r9,  %r15      # B

    # alpha in xmm0, beta in xmm1 -- broadcast into xmm regs we keep around
    vmovddup %xmm0, %xmm14   # xmm14 = {alpha, alpha} (low 128, used for scalar too)
    vmovddup %xmm1, %xmm15   # xmm15 = {beta, beta}
    # broadcast to full ymm as well for vector scaling
    vbroadcastsd %xmm0, %ymm12   # alpha broadcast (ymm12)
    vbroadcastsd %xmm1, %ymm13   # beta broadcast  (ymm13)

    testq   %r10, %r10
    jle     .Ldone
    testq   %r11, %r11
    jle     .Ldone
    testq   %r12, %r12
    jle     .Ldone

    xorq    %rbx, %rbx       # rbx = i, loop counter over ni

.Lloop_i:
    # Compute pointer to C row i: rcx_row = C + i*nj*8
    movq    %rbx, %rax
    imulq   %r11, %rax       # rax = i*nj
    leaq    (%r13,%rax,8), %rbp   # rbp = &C[i*nj]   (row pointer for C), persists through this i

    # Compute pointer to A row i: &A[i*nk]
    movq    %rbx, %rax
    imulq   %r12, %rax       # rax = i*nk
    leaq    (%r14,%rax,8), %r8    # r8 = &A[i*nk], reuse r8 (saved original A not needed anymore per-i; r14 holds base A)

    # ---- Step 1: scale C row by beta: C[i, j] *= beta for j in [0, nj) ----
    movq    %r11, %rcx       # rcx = nj (loop counter for columns)
    movq    %rbp, %rdx       # rdx = pointer into C row for scaling pass
    cmpq    $4, %rcx
    jl      .Lscale_tail_setup

.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail_setup
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_tail_setup:
    testq   %rcx, %rcx
    jle     .Lscale_done

.Lscale_tail:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscale_tail

.Lscale_done:

    # ---- Step 2: for each k in [0, nk): C[i,:] += alpha*A[i,k] * B[k,:] ----
    xorq    %r9, %r9         # r9 = k  (careful: r9 originally held B base; need B base elsewhere)
    # We need B base pointer still available; it's stored in r15. Good, r9 free to use as k.

.Lloop_k:
    cmpq    %r12, %r9
    jge     .Lloop_k_done

    # load A[i,k]
    movq    %r9, %rax
    leaq    (%r8,%rax,8), %rdx    # &A[i*nk + k]
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1   # xmm1 = alpha * A[i,k]  (scalar, low lane)
    vmovddup %xmm1, %xmm1          # duplicate low->both lanes (xmm)
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # broadcast to full ymm: ymm1 = {aA,aA,aA,aA}

    # pointer to B row k: &B[k*nj]
    movq    %r9, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %rcx   # rcx = &B[k*nj]

    movq    %rbp, %rdx            # rdx = C row pointer (reset each k)
    movq    %r11, %rax            # rax = nj (col counter)

.Lloop_j_vec:
    cmpq    $4, %rax
    jl      .Lloop_j_tail_setup
    vmovupd (%rcx), %ymm2          # B[k, j..j+3]
    vmovupd (%rdx), %ymm3          # C[i, j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3  # ymm3 = ymm3 + ymm1*ymm2
    vmovupd %ymm3, (%rdx)
    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .Lloop_j_vec

.Lloop_j_tail_setup:
    testq   %rax, %rax
    jle     .Lloop_j_done

.Lloop_j_tail:
    vmovsd  (%rcx), %xmm2
    vmovsd  (%rdx), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rax
    jnz     .Lloop_j_tail

.Lloop_j_done:
    incq    %r9
    jmp     .Lloop_k

.Lloop_k_done:
    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Lloop_i

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm
