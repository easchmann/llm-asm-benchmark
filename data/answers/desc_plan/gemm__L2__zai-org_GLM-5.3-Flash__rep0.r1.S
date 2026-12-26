# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# C = alpha*A*B + beta*C
# Row-major, AVX only (no FMA), GNU as, AT&T syntax, SysV x86-64.
#
# Note on alpha/beta broadcast: the register form of vbroadcastsd (ymm, xmm)
# is AVX2, and vmovddup xmm->ymm has no valid VEX register form, so the
# doubles are spilled to the stack and broadcast from memory (AVX1-legal).

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # restore 16-byte stack alignment; 0(%rsp) = scratch slot

# Arguments:
#   ni = %rdi, nj = %rsi, nk = %rdx, alpha = %xmm0, beta = %xmm1,
#   C = %rcx, A = %r8, B = %r9

    mov %rsi, %r12
    shl $3, %r12            # r12 = nj*8  (row stride of B and C in bytes)
    mov %rdx, %r13
    shl $3, %r13            # r13 = nk*8  (row stride of A in bytes)
    mov %rcx, %rbx          # rbx = current C row pointer
    mov %r8,  %rbp          # rbp = current A row pointer
                            # r9  = B base pointer (unchanged)
                            # rdx = nk kept for k-loop bounds
                            # rdi = ni, i-loop countdown counter

    vmovsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm10   # ymm10 = alpha broadcast
    vmovsd  %xmm1, (%rsp)
    vbroadcastsd (%rsp), %ymm11   # ymm11 = beta broadcast

# Register roles:
#   rbx = C row base, rbp = A row base, r14 = column byte offset in row,
#   r15 = k counter, r10 = B row+column pointer, rax = scratch
#   ymm0-3 : accumulators (16-wide tile), ymm6-9 : beta*C blocks
#   ymm12 : broadcast A[i,k], ymm13/ymm14 : scratch

.rowloop:
    xor %r14, %r14

# ---------------- Phase 1: 16-column (4x256-bit) tiles ----------------
.p1cond:
    mov %r12, %rax
    sub %r14, %rax
    cmp $128, %rax
    jb .p1end

    # accumulators = 0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # ymm6..9 = beta * C[i, j..j+15]
    vmovupd (%rbx,%r14,1), %ymm13
    vmulpd %ymm11, %ymm13, %ymm6
    vmovupd 32(%rbx,%r14,1), %ymm13
    vmulpd %ymm11, %ymm13, %ymm7
    vmovupd 64(%rbx,%r14,1), %ymm13
    vmulpd %ymm11, %ymm13, %ymm8
    vmovupd 96(%rbx,%r14,1), %ymm13
    vmulpd %ymm11, %ymm13, %ymm9

    lea (%r9,%r14,1), %r10  # r10 = &B[0, j]
    xor %r15, %r15
.p1k:
    vbroadcastsd (%rbp,%r15,8), %ymm12   # ymm12 = A[i,k]
    vmovupd (%r10), %ymm13
    vmulpd %ymm12, %ymm13, %ymm13
    vaddpd %ymm13, %ymm0, %ymm0
    vmovupd 32(%r10), %ymm13
    vmulpd %ymm12, %ymm13, %ymm13
    vaddpd %ymm13, %ymm1, %ymm1
    vmovupd 64(%r10), %ymm13
    vmulpd %ymm12, %ymm13, %ymm13
    vaddpd %ymm13, %ymm2, %ymm2
    vmovupd 96(%r10), %ymm13
    vmulpd %ymm12, %ymm13, %ymm13
    vaddpd %ymm13, %ymm3, %ymm3
    add %r12, %r10           # next B row
    inc %r15
    cmp %rdx, %r15
    jb .p1k

    # C[i, j..j+15] = alpha*acc + beta*C
    vmulpd %ymm10, %ymm0, %ymm0
    vaddpd %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r14,1)
    vmulpd %ymm10, %ymm1, %ymm1
    vaddpd %ymm7, %ymm1, %ymm1
    vmovupd %ymm1, 32(%rbx,%r14,1)
    vmulpd %ymm10, %ymm2, %ymm2
    vaddpd %ymm8, %ymm2, %ymm2
    vmovupd %ymm2, 64(%rbx,%r14,1)
    vmulpd %ymm10, %ymm3, %ymm3
    vaddpd %ymm9, %ymm3, %ymm3
    vmovupd %ymm3, 96(%rbx,%r14,1)

    add $128, %r14
    jmp .p1cond
.p1end:

# ---------------- Phase 2: 4-column (1x256-bit) tiles ----------------
.p2cond:
    mov %r12, %rax
    sub %r14, %rax
    cmp $32, %rax
    jb .p2end

    vxorpd %ymm0, %ymm0, %ymm0           # accumulator = 0
    vmovupd (%rbx,%r14,1), %ymm13
    vmulpd %ymm11, %ymm13, %ymm3         # ymm3 = beta * C[i, j..j+3]

    lea (%r9,%r14,1), %r10
    xor %r15, %r15
.p2k:
    vbroadcastsd (%rbp,%r15,8), %ymm12
    vmovupd (%r10), %ymm13
    vmulpd %ymm12, %ymm13, %ymm13
    vaddpd %ymm13, %ymm0, %ymm0
    add %r12, %r10
    inc %r15
    cmp %rdx, %r15
    jb .p2k

    vmulpd %ymm10, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r14,1)

    add $32, %r14
    jmp .p2cond
.p2end:

# ---------------- Phase 3: scalar tail (1-3 columns) ----------------
.p3:
    cmp %r12, %r14
    jae .p3end

    vxorpd %xmm0, %xmm0, %xmm0           # accumulator = 0
    lea (%r9,%r14,1), %r10
    xor %r15, %r15
.p3k:
    vmovsd (%rbp,%r15,8), %xmm13         # A[i,k]
    vmovsd (%r10), %xmm14                # B[k,j]
    vmulsd %xmm13, %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    add %r12, %r10
    inc %r15
    cmp %rdx, %r15
    jb .p3k

    vmovsd (%rbx,%r14,1), %xmm13         # C[i,j]
    vmulsd %xmm11, %xmm13, %xmm13        # beta*C
    vmulsd %xmm10, %xmm0, %xmm0          # alpha*acc
    vaddsd %xmm13, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%r14,1)

    add $8, %r14
    jmp .p3
.p3end:

    # advance to next row of A and C
    add %r12, %rbx
    add %r13, %rbp
    dec %rdi
    jnz .rowloop

    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size gemm, .-gemm
