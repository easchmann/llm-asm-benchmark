/* spark_flattening(long n, const double *q, double *flat)
 * x86-64 SysV, GNU as AT&T syntax. SSE2 scalar only; calls nothing.
 *
 * Cell k (k = -3 .. n+2) starts at q + 56*(k+3). Offsets within a cell:
 *   +8  x-velocity, +32 pressure, +40 gamma.
 * For a cell pointer c = start of cell j:
 *   p(j+1)=88(c), p(j-1)=-24(c), p(j+2)=144(c), p(j-2)=-80(c)
 *   u(j+1)=64(c), u(j-1)=-48(c), p(j)=32(c), gamma(j)=40(c)
 */

    .text
    .globl spark_flattening
    .type  spark_flattening, @function

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lc085(%rip), %xmm8        # 0.85
    movsd   .Lc075(%rip), %xmm9        # 0.75
    movsd   .Lc025(%rip), %xmm10       # 0.25
    movsd   .Lc1e99(%rip), %xmm11      # 1e-99
    movsd   .Lone(%rip), %xmm14        # 1.0
    movapd  %xmm8, %xmm12
    subsd   %xmm9, %xmm12              # c1 = 0.85 - 0.75
    movapd  %xmm9, %xmm13
    subsd   %xmm10, %xmm13             # c2 = 0.75 - 0.25
    xorpd   %xmm15, %xmm15             # 0.0
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7                # absolute-value mask

    xorl    %r8d, %r8d                 # i = 0
    leaq    168(%rsi), %rcx            # pointer to cell i (cell 0 = q+168)

.Louter:
    movapd  %xmm14, %xmm0              # running minimum = 1.0
    leaq    -56(%rcx), %r10            # j = i-1
    movl    $3, %r11d

.Linner:
    movsd   64(%r10), %xmm6            # u(j+1)
    ucomisd -48(%r10), %xmm6           # compare with u(j-1)
    jae     .Lnext                     # not (u(j+1) < u(j-1)) -> value is 1

    # d = |p(j+1) - p(j-1)|
    movsd   88(%r10), %xmm1
    subsd   -24(%r10), %xmm1
    andpd   %xmm7, %xmm1               # xmm1 = d

    # denom = max(|p(j+2) - p(j-2)|, 1e-99)
    movsd   144(%r10), %xmm2
    subsd   -80(%r10), %xmm2
    andpd   %xmm7, %xmm2
    maxsd   %xmm11, %xmm2

    # beta = d / denom
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3               # xmm3 = beta

    # z = d / (gamma(j) * p(j))
    movsd   32(%r10), %xmm4
    mulsd   40(%r10), %xmm4
    movapd  %xmm1, %xmm5
    divsd   %xmm4, %xmm5               # xmm5 = z

    # A = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
    movapd  %xmm8, %xmm6
    subsd   %xmm3, %xmm6
    divsd   %xmm12, %xmm6
    maxsd   %xmm15, %xmm6
    minsd   %xmm14, %xmm6

    # B = min((0.75 - z) / (0.75 - 0.25), 1)
    movapd  %xmm9, %xmm1
    subsd   %xmm5, %xmm1
    divsd   %xmm13, %xmm1
    minsd   %xmm14, %xmm1

    # val = max(A, B)
    maxsd   %xmm1, %xmm6

    # running min over j
    minsd   %xmm6, %xmm0

.Lnext:
    addq    $56, %r10
    decl    %r11d
    jnz     .Linner

    movsd   %xmm0, (%rdx)              # flat[i]
    addq    $8, %rdx
    addq    $56, %rcx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lc1e99:
    .double 1e-99
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
