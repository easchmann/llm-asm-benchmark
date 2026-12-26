# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V ABI: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
#
# A is n x m row-major. For each row i of A:
#   q[i]  = sum_j A[i][j] * p[j]
#   s[j] += r[i] * A[i][j]
# s is zeroed first since its initial contents are undefined.

    .text
    .globl  bicg
    .p2align 4
bicg:
    movq    8(%rsp), %r10           # r10 = r

    # r11 = m & -4   (index of the tail, multiple of 4)
    movq    %rdi, %r11
    andq    $-4, %r11

    # ---- clear s[j], j = 0 .. m-1 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lclear_vec:
    cmpq    %r11, %rax
    jae     .Lclear_scalar
    vmovupd %ymm0, (%rcx,%rax,8)    # s[j..j+3] = 0
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rdi, %rax
    jae     .Lrow
    vmovsd  %xmm0, (%rcx,%rax,8)    # s[j] = 0
    incq    %rax
    jmp     .Lclear_scalar

    # ---- main row loop: rdx = row A[i], rsi = rows remaining ----
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = q[i] accumulator
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in every lane
    xorl    %eax, %eax              # j = 0

    # vector body: 4 doubles per iteration
.Lvec:
    cmpq    %r11, %rax
    jae     .Lreduce
    vmovupd (%rdx,%rax,8), %ymm4    # ymm4 = A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm4, %ymm0   # A * p
    vaddpd  %ymm0, %ymm2, %ymm2     # acc += A * p
    vmulpd  %ymm3, %ymm4, %ymm1     # r[i] * A
    vmovupd (%rcx,%rax,8), %ymm5    # s[j..j+3]
    vaddpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)    # s[j..j+3] += r[i] * A
    addq    $4, %rax
    jmp     .Lvec

    # horizontal reduction of ymm2 into xmm0 low double:
    # ymm2 = a0,a1,a2,a3
    # xmm0 = a2,a3 ; vaddpd -> (a0+a2, a1+a3)
    # vhaddpd      -> low double = (a0+a2)+(a1+a3) = total
.Lreduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # scalar tail: j = r11 .. m-1
.Lscalar:
    cmpq    %rdi, %rax
    jae     .Lstore_q
    vmovsd  (%rdx,%rax,8), %xmm1    # a = A[i][j]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm2   # a * p[j]
    vaddsd  %xmm2, %xmm0, %xmm0     # sum += a * p[j]
    vmulsd  %xmm3, %xmm1, %xmm2     # a * r[i]
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2  # + s[j]
    vmovsd  %xmm2, (%rcx,%rax,8)    # s[j] += a * r[i]
    incq    %rax
    jmp     .Lscalar

.Lstore_q:
    vmovsd  %xmm0, (%r8)            # q[i] = sum
    addq    $8, %r10                # r++
    addq    $8, %r8                 # q++
    leaq    (%rdx,%rax,8), %rdx     # next row: rax == m here, so += 8*m bytes
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret
