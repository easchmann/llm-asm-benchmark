    .text
    .globl spark_flattening
    .type spark_flattening, @function

# void spark_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# Cell i data base pointer: q + 56*(i+3)
#   +0 density, +8 vx, +16 vy, +24 vz, +32 pressure, +40 gamma, +48 eint
#
# Strategy: iterate j from -1 to n computing val(j); keep a 3-deep rolling
# window (vm2 = val(j-2), vm1 = val(j-1), v0 = val(j)).  After computing
# val(j) for j >= 1 we can emit flat[j-1] = min(vm2, vm1, v0).

spark_flattening:
    # rsi points at cell -3; advance to cell 0 so that cell k is at
    # rsi + 56*k.
    addq    $168, %rsi              # &q[7*(0+3)] -> cell 0

    # Rolling registers: xmm4 = val(j-2), xmm5 = val(j-1)
    # (only needed once two values are available)
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5

    movq    $-1, %rcx               # j = -1
    xorl    %r8d, %r8d              # i = 0 (next output index)

    # Constants in registers that survive the loop.
    vmovsd  .LC_tiny(%rip),  %xmm10 # 1e-99
    vmovsd  .LC_one(%rip),   %xmm11 # 1.0
    vmovsd  .LC_p85(%rip),   %xmm12 # 0.85
    vmovsd  .LC_r10(%rip),   %xmm13 # 1/0.10 = 10.0
    vmovsd  .LC_p75(%rip),   %xmm14 # 0.75
    vmovsd  .LC_r50(%rip),   %xmm15 # 1/0.50 = 2.0

.Lloop:
    # ---- compute val(j) into xmm0 ----
    # rax = address of cell j  = rsi + 56*j
    imulq   $56, %rcx, %rax
    addq    %rsi, %rax              # rax -> cell j

    # d = |p[j+1] - p[j-1]|
    vmovsd  56+32(%rax), %xmm0      # p[j+1]
    vsubsd  -56+32(%rax), %xmm0, %xmm0
    vandpd  .LC_absmask(%rip), %xmm0, %xmm0   # d

    # den = max(|p[j+2] - p[j-2]|, 1e-99)
    vmovsd  112+32(%rax), %xmm1     # p[j+2]
    vsubsd  -112+32(%rax), %xmm1, %xmm1
    vandpd  .LC_absmask(%rip), %xmm1, %xmm1
    vmaxsd  %xmm10, %xmm1, %xmm1    # max(|..|, 1e-99)

    # beta = d / den
    vdivsd  %xmm1, %xmm0, %xmm2     # beta

    # z = d / (gamma[j] * p[j])
    vmovsd  40(%rax), %xmm3         # gamma[j]
    vmulsd  32(%rax), %xmm3, %xmm3  # gamma*p
    vdivsd  %xmm3, %xmm0, %xmm3     # z

    # shock test: u[j+1] < u[j-1] ?
    vmovsd  56+8(%rax), %xmm6       # u[j+1]
    vmovsd  -56+8(%rax), %xmm7      # u[j-1]
    vcomisd %xmm6, %xmm7            # compare u[j-1] vs u[j+1]
    jbe     .Lnoshock               # if !(u[j-1] > u[j+1]) -> value 1
                                    # (also takes the unordered/NaN path)

    # a = clamp01((0.85 - beta) * 10)
    vsubsd  %xmm2, %xmm12, %xmm0    # 0.85 - beta
    vmulsd  %xmm13, %xmm0, %xmm0
    vxorpd  %xmm8, %xmm8, %xmm8
    vmaxsd  %xmm8, %xmm0, %xmm0     # max(.,0)
    vminsd  %xmm11, %xmm0, %xmm0    # min(.,1)

    # b = min((0.75 - z) * 2, 1)
    vsubsd  %xmm3, %xmm14, %xmm1    # 0.75 - z
    vmulsd  %xmm15, %xmm1, %xmm1
    vminsd  %xmm11, %xmm1, %xmm1    # min(.,1)

    # val = max(a, b)
    vmaxsd  %xmm1, %xmm0, %xmm0
    jmp     .Lhave

.Lnoshock:
    vmovapd %xmm11, %xmm0           # 1.0

.Lhave:
    # ---- rolling minimum / output ----
    # window: xmm4 = val(j-2), xmm5 = val(j-1), xmm0 = val(j)
    cmpq    $1, %rcx
    jl      .Lshift                 # j < 1: not enough history yet

    vminsd  %xmm5, %xmm4, %xmm1
    vminsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r8,8)     # flat[j-1]
    incq    %r8

.Lshift:
    vmovapd %xmm5, %xmm4
    vmovapd %xmm0, %xmm5

    incq    %rcx
    cmpq    %rdi, %rcx
    jle     .Lloop                  # continue while j <= n

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_tiny:
    .double 1e-99
.LC_one:
    .double 1.0
.LC_p85:
    .double 0.85
.LC_r10:
    .double 10.0
.LC_p75:
    .double 0.75
.LC_r50:
    .double 2.0
