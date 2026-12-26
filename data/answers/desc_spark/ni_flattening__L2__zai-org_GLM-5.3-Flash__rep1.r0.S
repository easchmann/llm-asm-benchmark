# ni_flattening(long n, const double *q, double *flat)
#
# For each cell i in 0..n-1 (cell i occupies q[7*(i+2) .. 7*(i+2)+6],
# double index 7*(i+2) is at byte offset 56*i + 112 from q):
#   Delta = |p_{i+1} - p_{i-1}|          v=4 (p), v=1 (u), v=5 (gamma)
#   b = Delta / max(1e-99, |p_{i+2} - p_{i-2}|)
#   Z = Delta / (gamma_i * p_i)
#   a = max(0, min(1, (0.85 - b)/(0.85 - 0.75)))
#   f = max(a, min(1, (0.75 - Z)/(0.75 - 0.25)))  if u_{i+1} < u_i, else 1
#   flat[i] = f
    .text
    .globl ni_flattening
    .type  ni_flattening, @function
    .p2align 4
ni_flattening:
    # %rdi = n, %rsi = q, %rdx = flat
    testq %rdi, %rdi
    jle   .Lret                       # n >= 1 guaranteed, but be safe

    movq  %rdi, %rcx                  # iteration counter
    leaq  112(%rsi), %r8              # r8 = byte base of cell i's 7-tuple (i = 0)

    # Loop-invariant constants held in registers
    movapd .Labs(%rip), %xmm8         # |x| mask  (all bits set except sign)
    movsd  .Lone(%rip), %xmm9         # 1.0
    xorpd  %xmm10, %xmm10             # +0.0
    movsd  .Lc085(%rip), %xmm11       # 0.85
    movapd %xmm11, %xmm12
    subsd  .Lc075(%rip), %xmm12       # d1 = 0.85 - 0.75
    movsd  .Leta(%rip), %xmm14        # 1e-99
    movsd  .Lc075(%rip), %xmm15       # 0.75

    .p2align 4
.Lloop:
    # Delta = |p_{i+1} - p_{i-1}|      offsets: p(i+1)=+88, p(i-1)=-24
    movsd  88(%r8), %xmm0
    subsd  -24(%r8), %xmm0
    andpd  %xmm8, %xmm0               # xmm0 = Delta

    movapd %xmm0, %xmm1               # copy for Z

    # max(eta, |p_{i+2} - p_{i-2}|)    offsets: p(i+2)=+144, p(i-2)=-80
    movsd  144(%r8), %xmm2
    subsd  -80(%r8), %xmm2
    andpd  %xmm8, %xmm2
    movapd %xmm14, %xmm3
    maxsd  %xmm2, %xmm3               # xmm3 = max(1e-99, |p(i+2)-p(i-2)|)

    divsd  %xmm3, %xmm0               # xmm0 = b

    # a = max(0, min(1, (0.85 - b)/d1))
    movapd %xmm11, %xmm4
    subsd  %xmm0, %xmm4               # 0.85 - b
    divsd  %xmm12, %xmm4              # t1
    minsd  %xmm9, %xmm4               # min(1, t1)
    maxsd  %xmm10, %xmm4              # a

    # Z = Delta / (gamma_i * p_i)      offsets: gamma=+40, p_i=+32
    movsd  40(%r8), %xmm5
    mulsd  32(%r8), %xmm5             # gamma_i * p_i
    divsd  %xmm5, %xmm1               # Z

    # t2 = (0.75 - Z) / 0.5            (0.75-0.25 == 0.5 exactly; *2 == /0.5)
    movapd %xmm15, %xmm6
    subsd  %xmm1, %xmm6               # 0.75 - Z
    addsd  %xmm6, %xmm6               # /0.5
    minsd  %xmm9, %xmm6               # min(1, t2)

    # condition: u_{i+1} < u_i ?       offsets: u(i+1)=+64, u_i=+8
    movsd  64(%r8), %xmm2
    comisd 8(%r8), %xmm2
    jb     .Lshock
    movapd %xmm9, %xmm6               # f = 1
    jmp    .Lstore
.Lshock:
    maxsd  %xmm4, %xmm6               # f = max(a, min(1, t2))
.Lstore:
    movsd  %xmm6, (%rdx)
    addq   $8, %rdx
    addq   $56, %r8
    decq   %rcx
    jnz    .Lloop
.Lret:
    ret

    .section .rodata
    .p2align 4
.Labs:  .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
.Lone:  .double 1.0
.Lc085: .double 0.85
.Lc075: .double 0.75
.Leta:  .double 1e-99
