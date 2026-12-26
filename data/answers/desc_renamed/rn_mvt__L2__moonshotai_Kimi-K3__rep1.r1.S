    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function

# void cross_accumulate(const double *b, double *v, long n,
#                       const double *K, double *u, const double *c)
#   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
#   u += K b,  v += K^T c     (K column-major: K(i,j) = K[j*n + i])

cross_accumulate:
    pushq   %rbx
    movq    %rdx, %rbx
    shlq    $3, %rbx                      # rbx = 8*n (bytes per column of K)
    movq    %rcx, %r11                    # r11 = pointer to current column of K
    movq    %rbx, %rcx
    andq    $-32, %rcx                    # rcx = 8*(n & ~3), vector loop limit (bytes)
    xorl    %r10d, %r10d                  # j = 0

.Lcol:
    cmpq    %rdx, %r10
    jae     .Lret

    vbroadcastsd (%rdi,%r10,8), %ymm3     # ymm3 = b[j] in all 4 lanes
    vxorpd  %ymm4, %ymm4, %ymm4           # ymm4 = 0: dot-product accumulator
    xorl    %eax, %eax                    # rax = i * 8 (byte offset within column)

    # ---- vector loop: 4 rows per iteration ----
.Lvec:
    cmpq    %rcx, %rax
    jae     .Lreduce
    vmovupd (%r11,%rax), %ymm0            # K(i..i+3, j)
    vmulpd  %ymm3, %ymm0, %ymm1           # K(i,j)*b[j]
    vaddpd  (%r8,%rax), %ymm1, %ymm1      # + u(i)
    vmovupd %ymm1, (%r8,%rax)             # u(i) += K(i,j)*b[j]
    vmulpd  (%r9,%rax), %ymm0, %ymm0      # K(i,j)*c(i)
    vaddpd  %ymm0, %ymm4, %ymm4           # accumulate partial dot product
    addq    $32, %rax
    jmp     .Lvec

    # ---- reduce ymm4 to a scalar in the low lane of xmm4 ----
    # must happen BEFORE the scalar tail: VEX 128-bit ops zero ymm[255:128],
    # so scalar accumulation into xmm4 would destroy lanes 2-3 otherwise.
.Lreduce:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4           # xmm4 = [a0+a2, a1+a3]
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4           # low lane = full vector sum

    # ---- scalar remainder (n % 4 rows) ----
.Ltail:
    cmpq    %rbx, %rax
    jae     .Lstore
    vmovsd  (%r11,%rax), %xmm0            # K(i, j)
    vmulsd  %xmm3, %xmm0, %xmm1           # K(i,j)*b[j]
    vaddsd  (%r8,%rax), %xmm1, %xmm1      # + u(i)
    vmovsd  %xmm1, (%r8,%rax)             # u(i) += K(i,j)*b[j]
    vmulsd  (%r9,%rax), %xmm0, %xmm0      # K(i,j)*c(i)
    vaddsd  %xmm0, %xmm4, %xmm4           # accumulate dot (low lane only; upper lanes already folded)
    addq    $8, %rax
    jmp     .Ltail

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r10,8)          # v[j] += sum_i K(i,j)*c(i)

    leaq    (%r11,%rdx,8), %r11           # advance to next column of K
    addq    $1, %r10
    jmp     .Lcol

.Lret:
    vzeroupper
    popq    %rbx
    ret
    .size   cross_accumulate, .-cross_accumulate

    .section .note.GNU-stack,"",@progbits
