# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[i] = 0.0                             for i in [0, m)
#   for i in [0, n):
#     q[i] = 0.0
#     for j in [0, m):
#       s[j] += r[i] * A[i*m + j]
#       q[i] += A[i*m + j] * p[j]
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX 256-bit for the vector body and SSE scalar for remainders.
# No FMA, no AVX-512, no calls, no stack frames.

    .text
    .globl bicg
    .type bicg, @function

# Register map (steady state):
#   rbx  = m (row length in doubles)
#   rbp  = r cursor (advanced 8 bytes per row)
#   r12  = n (row loop counter)
#   r13  = A cursor (advanced 8*m bytes per row)
#   r14  = s base pointer (fixed)
#   r15  = p base pointer (fixed)
#   r11  = row stride in bytes = 8*m
#   r10  = j index within the current row
#   r8   = q cursor (advanced 8 bytes per row)
# Vector registers:
#   ymm15 = broadcast of r[i]; ymm0..ymm3 = four dot-product accumulators
#   ymm4  = A row chunk temp; ymm5 = s chunk temp; ymm6 = product scratch
#   ymm7  = zero constant (phase 1); xmm7 = scalar tail dot accumulator
#   xmm4  = r[i] scalar; xmm5/xmm2/xmm3 = scalar temps

bicg:
    movq    8(%rsp), %rax           # r pointer (7th arg, on stack) - read
                                    # before any pushes so offset stays 8

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              # m
    movq    %rsi, %r12              # n
    movq    %rax, %rbp              # r cursor
    movq    %rdx, %r13              # A cursor
    movq    %rcx, %r14              # s base (fixed)
    movq    %r9,  %r15              # p base (fixed)
    imulq   $8, %rbx, %r11          # row stride in bytes = 8*m

# --------------------------------------------------------------------
# PHASE 1: zero s[0 .. m-1]
# --------------------------------------------------------------------
    vxorpd  %ymm7, %ymm7, %ymm7    # 0.0 x4 (real +0.0)
    movq    %r14, %rax              # zeroing cursor
    movq    %rbx, %rcx              # element counter = m

.Lzvec:
    cmpq    $4, %rcx
    jl      .Lztail
    vmovupd %ymm7, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lzvec

.Lztail:
    testq   %rcx, %rcx
    jz      .Lph2
    movsd   %xmm7, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lztail

# --------------------------------------------------------------------
# PHASE 2: row loop, n iterations
# --------------------------------------------------------------------
.Lph2:
.Lrowloop:
    movsd   (%rbp), %xmm4           # r[i]
    addq    $8, %rbp
    vbroadcastsd %xmm4, %ymm15      # broadcast r[i] to all lanes (reg form)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm7, %xmm7, %xmm7    # scalar tail dot-product accumulator
    xorl    %r10d, %r10d            # j = 0

    # ---- main loop: 16 doubles (4 x ymm) per iteration ----
.Lmain:
    movq    %rbx, %rax
    subq    %r10, %rax
    cmpq    $16, %rax
    jl      .Lcleanup

    vmovupd    (%r13,%r10,8), %ymm4
    vmulpd     %ymm4, %ymm15, %ymm6          # r[i] * A chunk
    vmovupd    (%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, (%r14,%r10,8)          # s[j..j+3] += ...
    vmulpd     (%r15,%r10,8), %ymm4, %ymm6   # A chunk * p chunk
    vaddpd     %ymm6, %ymm0, %ymm0

    vmovupd    32(%r13,%r10,8), %ymm4
    vmulpd     %ymm4, %ymm15, %ymm6
    vmovupd    32(%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, 32(%r14,%r10,8)
    vmulpd     32(%r15,%r10,8), %ymm4, %ymm6
    vaddpd     %ymm6, %ymm1, %ymm1

    vmovupd    64(%r13,%r10,8), %ymm4
    vmulpd     %ymm4, %ymm15, %ymm6
    vmovupd    64(%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, 64(%r14,%r10,8)
    vmulpd     64(%r15,%r10,8), %ymm4, %ymm6
    vaddpd     %ymm6, %ymm2, %ymm2

    vmovupd    96(%r13,%r10,8), %ymm4
    vmulpd     %ymm4, %ymm15, %ymm6
    vmovupd    96(%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, 96(%r14,%r10,8)
    vmulpd     96(%r15,%r10,8), %ymm4, %ymm6
    vaddpd     %ymm6, %ymm3, %ymm3

    addq    $16, %r10
    jmp     .Lmain

    # ---- cleanup loop: 4 doubles (1 x ymm) per iteration ----
.Lcleanup:
    movq    %rbx, %rax
    subq    %r10, %rax
    cmpq    $4, %rax
    jl      .Lstail

    vmovupd    (%r13,%r10,8), %ymm4
    vmulpd     %ymm4, %ymm15, %ymm6
    vmovupd    (%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, (%r14,%r10,8)
    vmulpd     (%r15,%r10,8), %ymm4, %ymm6
    vaddpd     %ymm6, %ymm0, %ymm0

    addq    $4, %r10
    jmp     .Lcleanup

    # ---- scalar tail: 1..3 doubles (or all j when m <= 3) ----
.Lstail:
    cmpq    %rbx, %r10
    jge     .Lreduce
    movsd   (%r13,%r10,8), %xmm5           # A[i*m + j]
    movapd  %xmm4, %xmm2
    mulsd   %xmm5, %xmm2                   # r[i] * A[i*m + j]
    movsd   (%r14,%r10,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14,%r10,8)           # s[j] += r[i] * A[i*m + j]
    movsd   (%r15,%r10,8), %xmm2           # p[j]
    mulsd   %xmm5, %xmm2                   # A[i*m + j] * p[j]
    addsd   %xmm2, %xmm7                   # scalar tail dot partial
    incq    %r10
    jmp     .Lstail

    # ---- horizontal reduction -> q[i] ----
.Lreduce:
    vaddpd     %ymm1, %ymm0, %ymm0
    vaddpd     %ymm2, %ymm0, %ymm0
    vaddpd     %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2           # high 128 bits (AVX1, allowed)
    vaddpd     %xmm0, %xmm2, %xmm2          # {y2+y0, y3+y1}
    haddpd     %xmm2, %xmm2                 # lane 0 = full vector sum
    addsd      %xmm7, %xmm2                 # add scalar-tail partial
    movsd      %xmm2, (%r8)                 # q[i]
    addq       $8, %r8

    addq    %r11, %r13                      # advance A cursor one row
    decq    %r12
    jnz     .Lrowloop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg
