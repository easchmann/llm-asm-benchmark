# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B,
#                 rcx=tmp, r8=x, r9=y
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]
#
# Inner loop is vectorized 4 doubles at a time (pure AVX, no FMA),
# with a scalar SSE2 tail for the remaining 1-3 elements.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    push   %rbx
    push   %rbp
    push   %r14

    movq   %rdi, %rbx          # rbx = n (row stride / row element count)
    movq   %r8,  %r14          # r14 = original x pointer (reload each row)
    vmovaps %xmm0, %xmm8       # xmm8 = alpha
    vmovaps %xmm1, %xmm9       # xmm9 = beta
    leaq   (%r9,%rbx,8), %rbp  # rbp = y + n*8  (outer-loop end pointer)

    # limitBytes = (n & ~3) * 8 : byte length of the 4-wide prefix of each row
    movq   %rbx, %r11
    andq   $-4, %r11
    shlq   $3, %r11

.Lrow_loop:
    movq   %r14, %r8           # r8 = x (reset for this row)
    leaq   (%rsi,%r11), %r10   # r10 = vector-loop end for this row
    leaq   (%rsi,%rbx,8), %rax # rax = full-row end (start + n*8)

    # zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0 # vector A-row sum
    vxorpd %ymm1, %ymm1, %ymm1 # vector B-row sum
    vxorpd %xmm2, %xmm2, %xmm2 # scalar A-row tail sum
    vxorpd %xmm3, %xmm3, %xmm3 # scalar B-row tail sum

    # ---- vector loop: 4 doubles per iteration (AVX, no FMA) ----
.Lvec_loop:
    cmpq   %r10, %rsi
    jae    .Lvec_tail
    vmovupd (%rsi), %ymm2      # A row chunk
    vmovupd (%r8),  %ymm3      # x chunk
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0 # sumA += A*x
    vmovupd (%rdx), %ymm2      # B row chunk
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1 # sumB += B*x
    addq   $32, %rsi
    addq   $32, %rdx
    addq   $32, %r8
    jmp    .Lvec_loop

    # ---- scalar tail: 1-3 remaining elements (zero iterations if n%4==0) ----
.Lvec_tail:
    cmpq   %rax, %rsi
    jae    .Lrow_finish
    movsd  (%rsi), %xmm4
    mulsd  (%r8),  %xmm4
    addsd  %xmm4, %xmm2        # sumA_tail += A*x
    movsd  (%rdx), %xmm5
    mulsd  (%r8),  %xmm5
    addsd  %xmm5, %xmm3        # sumB_tail += B*x
    addq   $8, %rsi
    addq   $8, %rdx
    addq   $8, %r8
    jmp    .Lvec_tail

    # ---- finish the row: horizontal reductions + final combine ----
.Lrow_finish:
    # reduce ymm0 (A sums) to xmm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    addsd   %xmm4, %xmm0
    # reduce ymm1 (B sums) to xmm1
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    addsd   %xmm5, %xmm1
    # fold in scalar tail partials (harmless when the tail was empty)
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm1
    # y[i] = alpha*tmp[i] + beta*sumB
    movsd   %xmm8, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   %xmm9, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r9)
    # tmp[i] = sumA
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx
    addq    $8, %r9
    cmpq    %rbp, %r9
    jne     .Lrow_loop

    vzeroupper
    pop     %r14
    pop     %rbp
    pop     %rbx
    ret
    .size gesummv, .-gesummv
