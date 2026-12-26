# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A: n x m, row-major, A[i*m + j]
# s (m elements) and q (n elements) are outputs, initially undefined.
# q[i] = sum_j A[i][j] * p[j]
# s[j] += r[i] * A[i][j] for all i, j
#
# System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r (7th arg) at 8(%rsp)
# r10 = r, r11 = m & -4 (multiple-of-4 bound for the vector loops),
# rax = column index j, rsi = remaining row count.
# Only caller-saved registers are used.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10           # r (7th argument)
    movq    %rdi, %r11
    andq    $-4, %r11               # largest multiple of 4 <= m

    # ---- 1. Clear s (m doubles) -------------------------------------
    vpxor   %xmm1, %xmm1, %xmm1
    xorl    %eax, %eax
    cmpq    %r11, %rax
    jae     .Lclear_scalar
.Lclear_vec:
    vmovupd %ymm1, (%rcx,%rax,8)    # zero 4 doubles of s
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lclear_vec
.Lclear_scalar:
    cmpq    %rdi, %rax
    jae     .Lclear_done
.Lclear_tail:
    vmovsd  %xmm1, (%rcx,%rax,8)    # zero remaining doubles of s
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lclear_tail
.Lclear_done:

    # ---- 2. Loop over rows ------------------------------------------
    testq   %rsi, %rsi
    jz      .Ldone
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = row dot-product accumulator
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in all lanes

    xorl    %eax, %eax
    cmpq    %r11, %rax
    jae     .Lreduce
.Lvec:
    # dot product contribution
    vmovupd (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5     # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvec

.Lreduce:
    # horizontal sum of ymm2 (d0,d1,d2,d3) -> scalar in low lane of xmm0
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = d2,d3
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = d2+d0, d3+d1
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = total, total

.Lscalar:
    # scalar tail: elements j from r11 to m-1
    cmpq    %rdi, %rax
    jae     .Lstoreq
    vmovsd  (%rdx,%rax,8), %xmm1    # xmm1 = A[i][j]
    vmovsd  (%r9,%rax,8), %xmm5     # xmm5 = p[j]
    vmulsd  %xmm5, %xmm1, %xmm5     # xmm5 = A[i][j] * p[j]
    vaddsd  %xmm5, %xmm0, %xmm0     # accumulate into dot product
    vmulsd  %xmm3, %xmm1, %xmm1     # xmm1 = A[i][j] * r[i] (low lane of xmm3 = r[i])
    vmovsd  (%rcx,%rax,8), %xmm4    # s[j]
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)    # store s[j]
    incq    %rax
    jmp     .Lscalar

.Lstoreq:
    vmovsd  %xmm0, (%r8)            # q[i] = dot product
    addq    $8, %r10                # advance r
    addq    $8, %r8                 # advance q
    leaq    (%rdx,%rdi,8), %rdx     # advance A to next row (8*m bytes)
    decq    %rsi
    jnz     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   bicg, . - bicg
