# bicg — x86-64 System V, GNU assembler, AT&T syntax
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# for (i=0; i<m; i++) s[i] = 0;
# for (i=0; i<n; i++) {
#     q[i] = 0;
#     for (j=0; j<m; j++) {
#         s[j] += r[i] * A[i*m+j];
#         q[i] += A[i*m+j] * p[j];
#     }
# }
#
# Uses AVX/AVX2 (no FMA, no AVX-512). All vector loads/stores unaligned.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    pushq %rbx
    pushq %rbp
    # stack argument r was at 8(%rsp) on entry; after two pushes: 24(%rsp)
    movq  24(%rsp), %rbx              # rbx = cursor into r (r[i])

    # ---------------- Phase 0: zero s[0..m-1] ----------------
    movq  %rdi, %rbp                  # rbp = m
    andq  $-4, %rbp                   # rbp = m & ~3  (multiple-of-4 part)
    movq  %rcx, %r10                  # r10 = cursor into s (rcx stays = s base)
    vxorpd %xmm0, %xmm0, %xmm0        # 0.0 in all lanes
    movq  %rbp, %r11
    testq %r11, %r11
    jz    .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r10)             # s[j..j+3] = 0
    addq  $32, %r10
    subq  $4, %r11
    jnz   .Lzero_vec
.Lzero_tail:
    movq  %rdi, %r11
    andq  $3, %r11                    # tail element count (0..3)
    jz    .Lzero_done
.Lzero_scalar:
    vmovsd %xmm0, (%r10)              # s[j] = 0.0
    addq  $8, %r10
    decq  %r11
    jnz   .Lzero_scalar
.Lzero_done:

    # ---------------- Phase 1: row loop, i = 0..n-1 ----------------
.Lrow:
    vxorpd %ymm1, %ymm1, %ymm1        # q accumulator (vector part)
    movsd  (%rbx), %xmm2              # xmm2 = r[i]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = r[i] in all 4 lanes
    movq   %rcx, %rax                 # rax = cursor into s (reset each row)
    movq   %r9, %r10                  # r10 = cursor into p (reset each row)
    movq   %rbp, %r11                 # vector element count (round lots of 4)
    testq  %r11, %r11
    jz     .Ltail_init

.Lvec:
    vmovupd (%rdx), %ymm0             # A[i*m + j .. j+3]  (linear walk of A)
    vmulpd  %ymm2, %ymm0, %ymm4       # A * r[i]
    vmovupd (%rax), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rax)             # s[j..j+3] += A * r[i]
    vmovupd (%r10), %ymm3             # p[j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm4       # A * p
    vaddpd  %ymm4, %ymm1, %ymm1       # q accumulator += A * p
    addq   $32, %rdx
    addq   $32, %rax
    addq   $32, %r10
    subq   $4, %r11
    jnz    .Lvec

.Ltail_init:
    vxorpd %xmm6, %xmm6, %xmm6        # scalar q tail accumulator = 0.0
    movq   %rdi, %r11
    andq   $3, %r11                   # tail element count (0..3)
    jz     .Lrow_done
.Ltail:
    vmovsd  (%rdx), %xmm0             # A element
    vmulsd  %xmm2, %xmm0, %xmm0       # A * r[i]
    vmovsd  (%rax), %xmm5
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, (%rax)             # s[j] += A * r[i]
    vmovsd  (%r10), %xmm3             # p[j]
    vmulsd  %xmm2, %xmm3, %xmm3       # A * p[j]
    vaddsd  %xmm3, %xmm6, %xmm6       # q tail accumulator += A * p[j]
    addq   $8, %rdx
    addq   $8, %rax
    addq   $8, %r10
    decq   %r11
    jnz    .Ltail

.Lrow_done:
    # horizontal reduction of the vector q accumulator
    vextractf128 $1, %ymm1, %xmm4     # xmm4 = [q2, q3]
    vaddpd  %xmm1, %xmm4, %xmm4       # xmm4 = [q0+q2, q1+q3]
    vmovhlps %xmm4, %xmm4, %xmm5      # xmm5 = q1+q3
    vaddsd  %xmm5, %xmm4, %xmm4       # xmm4 = sum of 4 lanes
    vaddsd  %xmm6, %xmm4, %xmm4       # add scalar tail contribution
    vmovsd  %xmm4, (%r8)              # q[i] = result
    addq   $8, %r8                    # advance q cursor
    addq   $8, %rbx                   # advance r cursor
    decq   %rsi                       # row counter (n) counts down
    jnz    .Lrow

    vzeroupper
    popq   %rbp
    popq   %rbx
    ret
    .size bicg, .-bicg
