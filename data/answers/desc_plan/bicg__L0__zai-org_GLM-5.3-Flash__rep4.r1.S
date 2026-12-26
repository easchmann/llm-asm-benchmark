# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[i] = 0.0                                  for i in [0, m)
#   for i in [0, n):
#     q[i] = 0.0
#     for j in [0, m):
#       s[j] += r[i] * A[i*m + j]
#       q[i] += A[i*m + j] * p[j]
#
# GNU assembler, AT&T syntax, x86-64 System V.
# AVX 256-bit vector body, SSE2/AVX scalar tails. No FMA, no SSE3
# (haddpd avoided), no AVX-512, no calls, no stack frames.
#
# Register map:
#   rbx = m, r12 = n, rbp = r cursor, r13 = A cursor, r14 = s base,
#   r15 = p base, r11 = 8*m (row stride), r10 = j index, r8 = q cursor
#   ymm15 = broadcast of r[i]; ymm0..ymm3 = four dot-product accumulators
#   ymm4/5/6 = A chunk / s chunk / product temps; ymm7 = zero (s init)
#   xmm4/5/6 = scalar temps, used ONLY after the vector loops are done
#     (their ymm aliases ymm4/5/6 are dead by then)
#   xmm0 = lane 0 of the live ymm0 accumulator: the scalar-tail partial
#     is added here with addsd, so no accumulator's low half is clobbered
#   xmm1/xmm2 = reduction temps, used only AFTER ymm1/ymm2 were merged
#
# NOTE on the previous version's bug: xmm and ymm registers with the same
# number alias (low 128 bits). Writing ymm4 destroyed the scalar r[i] kept
# in xmm4, and writing xmm2/xmm3 in the tail corrupted the accumulators
# ymm2/ymm3 that the horizontal reduction merged afterwards. This version
# keeps those lifetimes strictly separate.

    .text
    .globl bicg
    .type bicg, @function

bicg:
    movq    8(%rsp), %rax           # r pointer (7th arg, on stack) - must
                                    # be read before any pushes (offset 8)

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
# PHASE 1: s[0 .. m-1] = 0.0
# --------------------------------------------------------------------
    vxorpd  %ymm7, %ymm7, %ymm7     # 4 x +0.0 (also zeroes xmm7)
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
    jz      .Lrow
    movsd   %xmm7, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lztail

# --------------------------------------------------------------------
# PHASE 2: row loop, exactly n iterations
# --------------------------------------------------------------------
.Lrow:
    vbroadcastsd (%rbp), %ymm15     # ymm15 = r[i] (memory-source broadcast)
    addq    $8, %rbp                # advance r cursor by one element
    vxorpd  %ymm0, %ymm0, %ymm0     # four independent dot accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %r10d, %r10d            # j = 0

    # ---- main loop: 16 doubles (4 x ymm) per iteration ----
.Lmain:
    movq    %rbx, %rax
    subq    %r10, %rax
    cmpq    $16, %rax
    jl      .Lcleanup

    vmovupd    (%r13,%r10,8), %ymm4           # A row chunk k=0
    vmulpd     %ymm4, %ymm15, %ymm6           # r[i] * A chunk
    vmovupd    (%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, (%r14,%r10,8)           # s[j..j+3] += ...
    vmulpd     (%r15,%r10,8), %ymm4, %ymm6    # A chunk * p chunk
    vaddpd     %ymm6, %ymm0, %ymm0

    vmovupd    32(%r13,%r10,8), %ymm4         # k=1
    vmulpd     %ymm4, %ymm15, %ymm6
    vmovupd    32(%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, 32(%r14,%r10,8)
    vmulpd     32(%r15,%r10,8), %ymm4, %ymm6
    vaddpd     %ymm6, %ymm1, %ymm1

    vmovupd    64(%r13,%r10,8), %ymm4         # k=2
    vmulpd     %ymm4, %ymm15, %ymm6
    vmovupd    64(%r14,%r10,8), %ymm5
    vaddpd     %ymm6, %ymm5, %ymm5
    vmovupd    %ymm5, 64(%r14,%r10,8)
    vmulpd     64(%r15,%r10,8), %ymm4, %ymm6
    vaddpd     %ymm6, %ymm2, %ymm2

    vmovupd    96(%r13,%r10,8), %ymm4         # k=3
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
    # r[i] is reloaded from memory (-8(%rbp)) instead of relying on a
    # scalar register, since the vector loops above wrote ymm4 = xmm4.
    # Temps are xmm4/xmm5/xmm6 only; ymm4/5/6 are dead after the loops.
    # The scalar dot-product partial is added into xmm0 (lane 0 of the
    # live ymm0 accumulator) so no accumulator is clobbered.
.Lstail:
    cmpq    %rbx, %r10
    jge     .Lreduce
    movsd   (%r13,%r10,8), %xmm5           # A[i*m + j]
    movsd   -8(%rbp), %xmm6                # r[i]
    mulsd   %xmm5, %xmm6                   # r[i] * A[i*m + j]
    movsd   (%r14,%r10,8), %xmm4
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r14,%r10,8)           # s[j] += r[i] * A[i*m + j]
    movsd   (%r15,%r10,8), %xmm4           # p[j]
    mulsd   %xmm5, %xmm4                   # A[i*m + j] * p[j]
    addsd   %xmm4, %xmm0                   # fold into ymm0 lane 0
    incq    %r10
    jmp     .Lstail

    # ---- horizontal reduction -> q[i] ----
.Lreduce:
    vaddpd     %ymm1, %ymm0, %ymm0          # merge the four accumulators
    vaddpd     %ymm2, %ymm0, %ymm0          # (ymm1/ymm2/ymm3 dead after)
    vaddpd     %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1           # {v2, v3} (AVX1, allowed)
    vaddpd     %xmm0, %xmm1, %xmm1          # {v0+v2, v1+v3}
    vpermilpd  $1, %xmm1, %xmm2             # {v1+v3, v0+v2}
    addsd      %xmm1, %xmm2                 # lane 0 = full vector sum
    movsd      %xmm2, (%r8)                 # q[i]
    addq       $8, %r8                      # advance q cursor

    addq    %r11, %r13                      # advance A cursor one row
    decq    %r12
    jnz     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg
