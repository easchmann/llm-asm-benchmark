# atax.S -- y = A^T (A x) for an m x n row-major matrix A.
# GNU as, AT&T syntax, x86-64 System V Linux. AVX (no AVX-512, no FMA needed).
#
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    .text
    .globl  atax
    .type   atax, @function
    .align  16
atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Callee-saved base pointers
    mov     %rdx, %rbx          # rbx = A
    mov     %rcx, %r12          # r12 = x
    mov     %r8,  %r13          # r13 = y
    mov     %r9,  %r14          # r14 = tmp

    # Precomputed sizes (all 64-bit arithmetic)
    mov     %rsi, %r15
    shl     $3, %r15            # r15 = row stride in bytes = n*8
    mov     %rsi, %r10
    shr     $2, %r10            # nv = n >> 2
    shl     $5, %r10            # r10 = fullbytes = nv*32  (multiple of 32)
    mov     %r15, %r11
    sub     %r10, %r11          # r11 = tailbytes = n*8 - fullbytes (0,8,16,24)

    # rdi still holds m (untouched throughout -- reloaded into rsi per pass)

    vzeroupper

# -------------------------------------------------------------------------
# Pass 1: tmp[i] = dot(A row i, x)
#   rdx = current A row pointer (advanced by r15 each row)
#   rcx = current tmp write pointer (advanced by 8 each row)
#   rsi = row countdown
# -------------------------------------------------------------------------
    mov     %rbx, %rdx
    mov     %r14, %rcx
    mov     %rdi, %rsi

.Lp1row:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar tail accumulator
    xor     %r8, %r8                # byte offset p

.Lp1vec:
    cmp     %r10, %r8
    jae     .Lp1vdone
    vmovupd (%rdx,%r8), %ymm3
    vmovupd (%r12,%r8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $32, %r8
    cmp     %r10, %r8
    jae     .Lp1vdone
    vmovupd (%rdx,%r8), %ymm3
    vmovupd (%r12,%r8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %r8
    jmp     .Lp1vec

.Lp1vdone:
    mov     %r10, %r8               # p = fullbytes
.Lp1stl:
    cmp     %r15, %r8
    jae     .Lp1red
    vmovsd  (%rdx,%r8), %xmm3
    vmulsd  (%r12,%r8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    add     $8, %r8
    jmp     .Lp1stl

.Lp1red:
    # Horizontal reduction of ymm0 (+ymm1) plus scalar tail
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0    # lane0 = s0, lane1 = s1
    vunpckhpd    %xmm0, %xmm0, %xmm1    # duplicate s1
    vaddsd       %xmm1, %xmm0, %xmm0    # s0 + s1
    vaddsd       %xmm2, %xmm0, %xmm0    # add tail sum
    vmovsd       %xmm0, (%rcx)

    add     %r15, %rdx
    add     $8, %rcx
    dec     %rsi
    jnz     .Lp1row

# -------------------------------------------------------------------------
# Zero fill y[0 .. n-1]
# -------------------------------------------------------------------------
    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %r8, %r8
.Lzvec:
    cmp     %r10, %r8
    jae     .Lzdone
    vmovupd %ymm2, (%r13,%r8)
    add     $32, %r8
    jmp     .Lzvec
.Lzdone:
    mov     %r10, %r8
.Lzstl:
    cmp     %r15, %r8
    jae     .Lzout
    vmovsd  %xmm2, (%r13,%r8)
    add     $8, %r8
    jmp     .Lzstl
.Lzout:

# -------------------------------------------------------------------------
# Pass 2: y[j] += tmp[i] * A[i][j]   for each row i, all j
#   rdx = current A row pointer (advances by r15)
#   rcx = current tmp read pointer (advances by 8)
#   ymm0 = broadcast tmp[i]; low xmm lane also serves scalar tail ops
# -------------------------------------------------------------------------
    mov     %rbx, %rdx
    mov     %r14, %rcx
    mov     %rdi, %rsi

.Lp2row:
    vbroadcastsd (%rcx), %ymm0
    xor     %r8, %r8

.Lp2vec:
    cmp     %r10, %r8
    jae     .Lp2vdone
    vmovupd (%rdx,%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%r13,%r8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r8)
    add     $32, %r8
    jmp     .Lp2vec

.Lp2vdone:
    mov     %r10, %r8
.Lp2stl:
    cmp     %r15, %r8
    jae     .Lp2adv
    vmulsd  (%rdx,%r8), %xmm0, %xmm3     # tmp[i] * A[i][j]
    vaddsd  (%r13,%r8), %xmm3, %xmm3     # + y[j]
    vmovsd  %xmm3, (%r13,%r8)
    add     $8, %r8
    jmp     .Lp2stl

.Lp2adv:
    add     %r15, %rdx
    add     $8, %rcx
    dec     %rsi
    jnz     .Lp2row

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   atax, .-atax
