# gesummv: y = alpha*A*x + beta*B*x
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512), no calls.
#
# Incoming:
#   rdi  = n (long, >= 1)
#   xmm0 = alpha, xmm1 = beta
#   rsi  = A, rdx = B (n x n row-major doubles)
#   rcx  = tmp (unused by this implementation)
#   r8   = x, r9 = y (n doubles each; y write-only)
#
# rsi/rdx are running pointers that walk both matrices linearly: after
# processing all n elements of a row they already point at the next row,
# so no extra row advance is performed.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    # rcx held tmp, which we never need; reuse it as the x base pointer.
    movq    %r8, %rcx            # rcx = x base (must survive all rows)
    movq    %rdi, %r10           # r10 = row counter (n rows)

.Lrow_loop:
    # ---- per-row setup: zero all accumulators, reset counters/pointers
    vxorpd  %ymm2,  %ymm2,  %ymm2    # dotA accumulators
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm4,  %ymm4,  %ymm4
    vxorpd  %ymm5,  %ymm5,  %ymm5
    vxorpd  %ymm6,  %ymm6,  %ymm6    # dotB accumulators
    vxorpd  %ymm7,  %ymm7,  %ymm7
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %xmm14, %xmm14, %xmm14   # scalar tail partial dotA
    vxorpd  %xmm15, %xmm15, %xmm15   # scalar tail partial dotB
    movq    %rcx, %r8                # r8 = x running pointer, reset each row
    movq    %rdi, %r11               # r11 = elements remaining in this row

    # ---- vector loop, blocks of 16 elements (unrolled 4 chunks of 4)
.Lvec4:
    cmpq    $16, %r11
    jb      .Lvec1
    vmovupd (%r8), %ymm10
    vmulpd  (%rsi), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm2, %ymm2
    vmulpd  (%rdx), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6

    vmovupd 32(%r8), %ymm10
    vmulpd  32(%rsi), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3
    vmulpd  32(%rdx), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    vmovupd 64(%r8), %ymm10
    vmulpd  64(%rsi), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm4, %ymm4
    vmulpd  64(%rdx), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm8, %ymm8

    vmovupd 96(%r8), %ymm10
    vmulpd  96(%rsi), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    vmulpd  96(%rdx), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm9, %ymm9

    addq    $128, %rsi
    addq    $128, %rdx
    addq    $128, %r8
    subq    $16, %r11
    jmp     .Lvec4

    # ---- vector loop, single chunks of 4 elements (covers floor(n/4) total)
.Lvec1:
    cmpq    $4, %r11
    jb      .Ltail
    vmovupd (%r8), %ymm10
    vmulpd  (%rsi), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm2, %ymm2
    vmulpd  (%rdx), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %r11
    jmp     .Lvec1

    # ---- scalar tail loop (n mod 4 elements)
.Ltail:
    testq   %r11, %r11
    jz      .Lreduce
    vmovsd  (%r8), %xmm12
    vmulsd  (%rsi), %xmm12, %xmm13
    vaddsd  %xmm13, %xmm14, %xmm14
    vmulsd  (%rdx), %xmm12, %xmm13
    vaddsd  %xmm13, %xmm15, %xmm15
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %r11
    jmp     .Ltail

    # ---- horizontal reduction and combine
.Lreduce:
    # dotA: fold ymm2..ymm5 -> 4 lanes -> 2 lanes -> 1 lane, then add tail
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2       # 2 lanes: {a0+a2, a1+a3}
    vhaddpd %xmm2, %xmm2, %xmm2       # full dot in both lanes
    vaddsd  %xmm14, %xmm2, %xmm2      # fold scalar tail (adds 0 if none)
    # dotB: same from ymm6..ymm9
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6
    vextractf128 $1, %ymm6, %xmm3
    vaddpd  %xmm3, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    vaddsd  %xmm15, %xmm6, %xmm6
    # y[i] = alpha*dotA + beta*dotB  (alpha/beta in xmm0/xmm1 are read-only)
    vmulsd  %xmm0, %xmm2, %xmm3       # alpha * dotA
    vmulsd  %xmm1, %xmm6, %xmm4       # beta  * dotB
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)
    addq    $8, %r9

    # rsi/rdx already point at the next row after the loops above;
    # no additional per-row pointer adjustment is needed.
    decq    %r10
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size  gesummv, .-gesummv
