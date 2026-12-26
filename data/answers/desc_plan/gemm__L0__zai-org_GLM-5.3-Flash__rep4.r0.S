# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i*nj+j] = beta*C[i*nj+j] + sum_k alpha*A[i*nk+k]*B[k*nj+j]
#
# GNU assembler, AT&T syntax, System V x86-64.
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # ymm3 = beta broadcast to 4 lanes (kept for whole function)
    vbroadcastsd %xmm1, %ymm3

    # rsi = 8*nj (row stride of B and C in bytes, kept constant)
    shlq $3, %rsi
    # r13 = (nj & ~15)*8  : byte bound for 16-column vector blocks
    movq %rsi, %r13
    andq $-128, %r13
    # r15 = (nj & ~3)*8   : byte bound for full 4-double chunks
    movq %rsi, %r15
    andq $-32, %r15
    # rdx stays = nk (iteration count for k loops)

.Lrow_loop:                     # one C row per iteration; rdi = rows left
    movq %rsi, %rax             # rax = row byte end bound (nj*8) for Phase C
    xorq %r14, %r14             # r14 = column byte offset jp within the row

# ---------------------------------------------------------------- Phase A
# 16-column blocks: 4 accumulators of 4 doubles each, k loop inside.
.LphaseA:
    cmpq %r13, %r14
    jae .LphaseB

    leaq (%rcx,%r14), %r10      # &C[i][j] of block start
    # acc = beta * C (fuses the C *= beta step)
    vmulpd (%r10), %ymm3, %ymm4
    vmulpd 32(%r10), %ymm3, %ymm5
    vmulpd 64(%r10), %ymm3, %ymm6
    vmulpd 96(%r10), %ymm3, %ymm7

    movq %r8, %r12              # A row pointer, +8 per k
    leaq (%r9,%r14), %rbx       # B block pointer, +8*nj per k
    movq %rdx, %r11             # k = nk
.La_kloop:
    testq %r11, %r11
    je .La_kdone
    vmulsd (%r12), %xmm0, %xmm2         # t = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    vmulpd (%rbx), %ymm2, %ymm9         # t * B[k][j..j+3]
    vaddpd %ymm9, %ymm4, %ymm4
    vmulpd 32(%rbx), %ymm2, %ymm9
    vaddpd %ymm9, %ymm5, %ymm5
    vmulpd 64(%rbx), %ymm2, %ymm9
    vaddpd %ymm9, %ymm6, %ymm6
    vmulpd 96(%rbx), %ymm2, %ymm9
    vaddpd %ymm9, %ymm7, %ymm7
    addq %rsi, %rbx
    addq $8, %r12
    decq %r11
    jmp .La_kloop
.La_kdone:
    vmovupd %ymm4, (%r10)
    vmovupd %ymm5, 32(%r10)
    vmovupd %ymm6, 64(%r10)
    vmovupd %ymm7, 96(%r10)
    addq $128, %r14
    jmp .LphaseA

# ---------------------------------------------------------------- Phase B
# leftover full 4-double chunks: single accumulator
.LphaseB:
    cmpq %r15, %r14
    jae .LphaseC

    leaq (%rcx,%r14), %r10
    vmulpd (%r10), %ymm3, %ymm4         # acc = beta * C
    movq %r8, %r12
    leaq (%r9,%r14), %rbx
    movq %rdx, %r11
.Lb_kloop:
    testq %r11, %r11
    je .Lb_kdone
    vmulsd (%r12), %xmm0, %xmm2         # t = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    vmulpd (%rbx), %ymm2, %ymm9         # t * B[k][j..j+3]
    vaddpd %ymm9, %ymm4, %ymm4
    addq %rsi, %rbx
    addq $8, %r12
    decq %r11
    jmp .Lb_kloop
.Lb_kdone:
    vmovupd %ymm4, (%r10)
    addq $32, %r14
    jmp .LphaseB

# ---------------------------------------------------------------- Phase C
# scalar tail: 1..3 remaining columns
.LphaseC:
    cmpq %rax, %r14
    jae .Lrow_done

    leaq (%rcx,%r14), %r10              # &C[i][j]
    vmulsd (%r10), %xmm1, %xmm2         # C *= beta (once, before k loop)
    vmovsd %xmm2, (%r10)
    movq %r8, %r12
    leaq (%r9,%r14), %rbx
    movq %rdx, %r11
.Lc_kloop:
    testq %r11, %r11
    je .Lc_kdone
    vmulsd (%r12), %xmm0, %xmm2         # t = alpha * A[i][k]
    vmulsd (%rbx), %xmm2, %xmm2         # t * B[k][j]
    vaddsd (%r10), %xmm2, %xmm2         # + C
    vmovsd %xmm2, (%r10)
    addq %rsi, %rbx
    addq $8, %r12
    decq %r11
    jmp .Lc_kloop
.Lc_kdone:
    addq $8, %r14
    jmp .LphaseC

# ---------------------------------------------------------------- row done
.Lrow_done:
    addq %rsi, %rcx                     # next C row
    leaq (%r8,%rdx,8), %r8              # next A row (+8*nk)
    decq %rdi
    jnz .Lrow_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemm, .-gemm
