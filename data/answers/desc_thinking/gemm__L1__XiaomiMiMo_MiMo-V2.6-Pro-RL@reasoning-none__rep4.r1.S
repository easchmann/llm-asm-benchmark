.text
.globl gemm
.type gemm, @function

# gemm(long ni, long nj, long nk,
#      double alpha, double beta,
#      double *C, const double *A, const double *B)
#
# SysV calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8 = A
#   r9 = B

gemm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Spill runtime arguments to stack (8-byte slots):
    #   -8(%rbp)  = ni
    #   -16(%rbp) = nj
    #   -24(%rbp) = nk
    #   -32(%rbp) = C
    #   -40(%rbp) = A
    #   -48(%rbp) = B
    #   -56(%rbp) = alpha
    #   -64(%rbp) = beta
    #   -72(%rbp) = loop counters scratch
    #
    # rsp must remain 16-byte aligned at call sites. After `push rbp`
    # and `mov rsp,rbp`, rsp is 8 mod 16. Then 5 pushes bring it to
    # -40 relative to original rsp, i.e. 8 mod 16 again. We then subtract
    # 24 bytes of scratch so total stack adjustment is a multiple of 16.
    sub $24, %rsp

    mov %rdi, -8(%rbp)        # ni
    mov %rsi, -16(%rbp)       # nj
    mov %rdx, -24(%rbp)       # nk
    mov %rcx, -32(%rbp)       # C
    mov %r8, -40(%rbp)        # A
    mov %r9, -48(%rbp)        # B
    movsd %xmm0, -56(%rbp)    # alpha
    movsd %xmm1, -64(%rbp)    # beta

    # ------------------------------------------------------------
    # Phase 1: C[i][j] = beta * C[i][j]  for all i, j
    # ------------------------------------------------------------
    mov -32(%rbp), %rdi       # rdi = C
    mov -8(%rbp), %rax
    imul -16(%rbp), %rax      # rax = ni * nj = total element count
    mov %rax, %r8             # r8 = total

    vbroadcastsd -64(%rbp), %ymm15   # v15 = [beta,beta,beta,beta] (y)

    # Main scale loop: 4 ymm (32 doubles) per iteration
    xor %r9, %r9              # r9 = index counter
.Lscale4:
    cmp %rax, %r9
    jae .Lscale_tail
    # check we have at least 32 elements left
    mov %rax, %r10
    sub %r9, %r10
    cmp $32, %r10
    jb .Lscale_tail

    vmovupd (%rdi), %ymm0
    vmovupd 32(%rdi), %ymm2
    vmovupd 64(%rdi), %ymm3
    vmovupd 96(%rdi), %ymm4
    vmulpd %ymm15, %ymm0, %ymm0
    vmulpd %ymm15, %ymm2, %ymm2
    vmulpd %ymm15, %ymm3, %ymm3
    vmulpd %ymm15, %ymm4, %ymm4
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm2, 32(%rdi)
    vmovupd %ymm3, 64(%rdi)
    vmovupd %ymm4, 96(%rdi)
    add $128, %rdi
    add $32, %r9
    jmp .Lscale4

.Lscale_tail:
    cmp %rax, %r9
    jae .Lscale_done
    # scalar tail
.Lscale_small:
    vmovsd (%rdi), %xmm0
    vmulsd %xmm0, %xmm15, %xmm0
    vmovsd %xmm0, (%rdi)
    add $8, %rdi
    inc %r9
    cmp %rax, %r9
    jb .Lscale_small

.Lscale_done:
    # ------------------------------------------------------------
    # Phase 2: C[i][j] += alpha * sum_k A[i][k]*B[k][j]
    # ------------------------------------------------------------
    vbroadcastsd -56(%rbp), %ymm14   # v14 = alpha broadcast

    xor %r12, %r12              # r12 = i (row index)

.Lrow:
    mov -8(%rbp), %rax
    cmp %rax, %r12
    jge .Ldone

    # rdi = &C[i][0]
    mov -32(%rbp), %rdi
    mov %r12, %rax
    imul -16(%rbp), %rax        # rax = i * nj
    lea (%rdi, %rax, 8), %rdi   # rdi = C + i*nj*8

    # r8 = &A[i][0]
    mov -40(%rbp), %r8
    mov %r12, %rax
    imul -24(%rbp), %rax        # rax = i * nk
    lea (%r8, %rax, 8), %r8     # r8 = A + i*nk*8

    # r9 = &B[0][0]  (start of B)
    mov -48(%rbp), %r9

    xor %r13, %r13              # r13 = k (k-loop index)

.Lk:
    mov -24(%rbp), %rax
    cmp %rax, %r13
    jge .Lrow_end

    # Broadcast A[i][k]
    vbroadcastsd (%r8), %ymm13   # v13 = a scalar broadcast
    add $8, %r8                  # A row pointer advances by one element
    inc %r13

    # Now accumulate into C row: C_row[j] += alpha * a * B[k][j]
    # r9 points to &B[k-1][0]... wait, we need B[k][j].
    # Reset B pointer each k iteration: B + k*nj*8
    # But we increment k. We can keep a B pointer in r10 too.
    # Let's recompute B pointer: r10 = B + (k-1)*nj*8
    mov -48(%rbp), %r10
    mov %r13, %rax
    dec %rax
    imul -16(%rbp), %rax
    lea (%r10, %rax, 8), %r10   # r10 = &B[k-1][0]

    xor %r14, %r14              # r14 = column offset j (in doubles)

.Lj:
    mov -16(%rbp), %rax
    cmp %rax, %r14
    jge .Lk

    # Try to process 8 (ymm) + 8 (ymm) = 16 doubles at a time.
    mov %rax, %r15
    sub %r14, %r15              # r15 = nj - j
    cmp $16, %r15
    jb .Lj_8

    # 16-wide: two ymm loads from B, two ymm loads from C
    vmovupd (%r10, %r14, 8), %ymm0
    vmovupd 32(%r10, %r14, 8), %ymm1
    vmulpd %ymm13, %ymm0, %ymm0
    vmulpd %ymm13, %ymm1, %ymm1
    vmulpd %ymm14, %ymm0, %ymm0   # * alpha
    vmulpd %ymm14, %ymm1, %ymm1
    vmovupd (%rdi, %r14, 8), %ymm2
    vmovupd 32(%rdi, %r14, 8), %ymm3
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    vmovupd %ymm0, (%rdi, %r14, 8)
    vmovupd %ymm1, 32(%rdi, %r14, 8)
    add $16, %r14
    jmp .Lj

.Lj_8:
    cmp $8, %r15
    jb .Lj_scalar

    vmovupd (%r10, %r14, 8), %ymm0
    vmulpd %ymm13, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd (%rdi, %r14, 8), %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %r14, 8)
    add $8, %r14
    jmp .Lj

.Lj_scalar:
    vmovsd (%r10, %r14, 8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd (%rdi, %r14, 8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi, %r14, 8)
    inc %r14
    jmp .Lj

.Lrow_end:
    inc %r12
    jmp .Lrow

.Ldone:
    # restore stack
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    vzeroupper
    ret

.size gemm, .-gemm
