# ni_flattening: flattening coefficients for hydrodynamics scheme
# void ni_flattening(long n, const double *q, double *flat)
#
# q layout: cell j (j from -2 to n+1), 7 doubles at q[7*(j+2) + k]:
#   k=0 density, k=1 u, k=2 v, k=3 w, k=4 p, k=5 gamma, k=6 e
# flat[i] = f_i for 0 <= i < n
#
# Per cell i:
#   dp = |p_{i+1} - p_{i-1}|
#   b  = dp / max(1e-99, |p_{i+2} - p_{i-2}|)
#   Z  = dp / (gamma_i * p_i)
#   a  = max(0, min(1, (0.85 - b)/0.10))
#   f  = (u_{i+1} < u_i) ? max(a, min(1, (0.75 - Z)/0.5)) : 1

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi              # n <= 0 -> nothing to do
    jle     .Ldone
    movq    %rdi, %rcx              # loop counter
    movq    %rsi, %r8               # r8 = q + 56*i  (byte offset for cell i base index)
    lea     .Lconsts(%rip), %r9
    movapd  .Lsign(%rip), %xmm0     # abs mask  (|x| via andpd)
    movsd   .Lone(%rip), %xmm10     # 1.0
    movsd   .Leta(%rip), %xmm11     # 1e-99
    movsd   .Lc085(%rip), %xmm12    # 0.85
    movsd   .Lc075(%rip), %xmm13    # 0.75
    movsd   .Lten(%rip), %xmm14     # 10.0  (= 1/0.10)
    movsd   .Ltwo(%rip), %xmm15     # 2.0   (= 1/0.5)
    pxor    %xmm8, %xmm8            # +0.0

    .align 16
.Lloop:
    # dp = |p_{i+1} - p_{i-1}|           p_{i+1} at 56i+200, p_{i-1} at 56i+88
    movsd   200(%r8), %xmm1
    movsd   88(%r8), %xmm2
    subsd   %xmm1, %xmm2            # p_{i-1} - p_{i+1}
    andpd   %xmm0, %xmm2            # dp = |...|          -> xmm2

    # denom = max(eta, |p_{i+2} - p_{i-2}|)   p_{i+2} at 56i+256, p_{i-2} at 56i+32
    movsd   256(%r8), %xmm4
    movsd   32(%r8), %xmm5
    subsd   %xmm4, %xmm5
    andpd   %xmm0, %xmm5
    maxsd   %xmm11, %xmm5           # xmm5 = max(|dp2|, eta)
    movsd   %xmm2, %xmm6
    divsd   %xmm5, %xmm6            # b = dp / denom      -> xmm6

    # a = max(0, min(1, (0.85 - b) * 10))
    movsd   %xmm12, %xmm7
    subsd   %xmm6, %xmm7            # 0.85 - b
    mulsd   %xmm14, %xmm7           # * 10
    minsd   %xmm10, %xmm7           # min 1
    maxsd   %xmm8, %xmm7            # max 0               -> a in xmm7

    # Z = dp / (gamma_i * p_i)           p_i at 56i+144, gamma_i at 56i+152
    movsd   144(%r8), %xmm3
    mulsd   152(%r8), %xmm3         # gamma_i * p_i
    divsd   %xmm3, %xmm2            # Z                   -> xmm2

    # zc = max(0, min(1, (0.75 - Z) * 2))
    movsd   %xmm13, %xmm9
    subsd   %xmm2, %xmm9            # 0.75 - Z
    mulsd   %xmm15, %xmm9           # * 2
    minsd   %xmm10, %xmm9           # min 1
    maxsd   %xmm8, %xmm9            # max 0               -> zc in xmm9

    # f = (u_i > u_{i+1}) ? max(a, zc) : 1     u_i at 56i+120, u_{i+1} at 56i+176
    movsd   120(%r8), %xmm3
    comisd  176(%r8), %xmm3         # compare u_i with u_{i+1}
    jbe     .Lnone                  # u_i <= u_{i+1} -> f = 1
    maxsd   %xmm9, %xmm7            # f = max(a, zc)
    jmp     .Lstore
.Lnone:
    movapd  %xmm10, %xmm7           # f = 1
.Lstore:
    movsd   %xmm7, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8
    decq    %rcx
    jne     .Lloop
.Ldone:
    ret

    .section .rodata
    .align 16
.Lsign:
    .quad   0x7fffffffffffffff      # abs mask (low)
    .quad   0                       # abs mask (high)
.Lone:
    .double 1.0
.Leta:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lten:
    .double 10.0
.Ltwo:
    .double 2.0

    .size   ni_flattening, .-ni_flattening
