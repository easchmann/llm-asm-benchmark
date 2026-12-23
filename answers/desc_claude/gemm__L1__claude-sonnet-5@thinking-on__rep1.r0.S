# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# C is ni x nj, A is ni x nk, B is nk x nj, all row-major.

.text
.globl gemm
.type gemm,@function
gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # r12 = ni
    mov  %rsi, %r13        # r13 = nj
    mov  %rdx, %r14        # r14 = nk
    mov  %rcx, %rbx        # rbx = current row pointer into C
    mov  %r8,  %r15        # r15 = current row pointer into A
    # %r9 already holds B base pointer; keep it unchanged

    vbroadcastsd %xmm0, %ymm4   # ymm4 = alpha broadcast to 4 lanes
    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta  broadcast to 4 lanes

    mov  %r13, %r8
    and  $-4, %r8           # r8 = nj rounded down to multiple of 4

.Louter:
    test %r12, %r12
    jz   .Lret

    # ---- C[i][j] = beta * C[i][j]  for j = 0..nj-1 ----
    xor  %rcx, %rcx
.Lscale_vec:
    cmp  %r8, %rcx
    jge  .Lscale_rem
    vmovupd (%rbx,%rcx,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rcx,8)
    add  $4, %rcx
    jmp  .Lscale_vec
.Lscale_rem:
    cmp  %r13, %rcx
    jge  .Lscale_done
    vmovsd (%rbx,%rcx,8), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rcx,8)
    inc  %rcx
    jmp  .Lscale_rem
.Lscale_done:

    # ---- accumulate: for k = 0..nk-1: C[i][:] += alpha*A[i][k]*B[k][:] ----
    mov  %r9, %r10          # r10 = pointer to row k of B, start at B base
    xor  %r11, %r11         # r11 = k
.Lk_loop:
    cmp  %r14, %r11
    jge  .Lk_done

    vmovsd (%r15,%r11,8), %xmm1    # xmm1 = A[i][k]
    vmulsd %xmm4, %xmm1, %xmm1     # xmm1 = alpha * A[i][k]
    vbroadcastsd %xmm1, %ymm1      # ymm1 = that scalar broadcast

    xor  %rcx, %rcx
.Lacc_vec:
    cmp  %r8, %rcx
    jge  .Lacc_rem
    vmovupd (%rbx,%rcx,8), %ymm2
    vmovupd (%r10,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    add  $4, %rcx
    jmp  .Lacc_vec
.Lacc_rem:
    cmp  %r13, %rcx
    jge  .Lacc_done
    vmovsd (%rbx,%rcx,8), %xmm2
    vmovsd (%r10,%rcx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%rcx,8)
    inc  %rcx
    jmp  .Lacc_rem
.Lacc_done:

    lea  (%r10,%r13,8), %r10   # advance B row pointer by nj doubles
    inc  %r11
    jmp  .Lk_loop
.Lk_done:

    lea  (%rbx,%r13,8), %rbx   # advance C row pointer by nj doubles
    lea  (%r15,%r14,8), %r15   # advance A row pointer by nk doubles
    dec  %r12
    jmp  .Louter

.Lret:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

.size gemm, .-gemm
