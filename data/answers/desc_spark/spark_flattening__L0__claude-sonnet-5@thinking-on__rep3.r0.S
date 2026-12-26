# spark_flattening: x86-64 AT&T syntax, SysV ABI, GNU assembler
#
# void spark_flattening(long n, const double *q, double *flat)
#
# q layout: cell idx (-3 <= idx <= n+2), 7 doubles per cell:
#   DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
# Q(idx, v) = q[7*(idx+3)+v]  =>  byte offset = 56*idx + 168 + 8*v
#
# We keep a running pointer r9 = base address of Q(i,0) for the current
# outer index i (so Q(i,v) = v*8(%r9), and Q(i+d,v) = 56*d + v*8(%r9)).

    .macro DO_II off
    movsd \off-80(%r9), %xmm1      # Q(ii-2,PRES)
    movsd \off-24(%r9), %xmm2      # Q(ii-1,PRES)
    movsd \off+88(%r9), %xmm3      # Q(ii+1,PRES)
    movsd \off+144(%r9), %xmm4     # Q(ii+2,PRES)

    movapd %xmm3, %xmm6
    subsd  %xmm2, %xmm6            # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    movapd %xmm4, %xmm7
    subsd  %xmm1, %xmm7            # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)

    movapd %xmm6, %xmm8
    andpd  .Labsmask(%rip), %xmm8  # ad = |dp|
    movapd %xmm7, %xmm9
    andpd  .Labsmask(%rip), %xmm9  # ad2 = |dp2|

    movsd  .Lthresh(%rip), %xmm10
    maxsd  %xmm9, %xmm10           # ad2c = max(ad2, 1e-99)

    movapd %xmm8, %xmm11
    divsd  %xmm10, %xmm11          # beta = ad / ad2c

    movsd  \off+40(%r9), %xmm12    # Q(ii,GAMC)
    mulsd  \off+32(%r9), %xmm12    # GAMC * Q(ii,PRES)
    movapd %xmm8, %xmm13
    divsd  %xmm12, %xmm13          # z = ad / (GAMC*PRES)

    movsd  .Lc085(%rip), %xmm1
    subsd  %xmm11, %xmm1           # 0.85 - beta
    divsd  %xmm15, %xmm1           # / (0.85-0.75)
    minsd  .Lone(%rip), %xmm1      # f = min(f, 1.0)
    maxsd  .Lzero(%rip), %xmm1     # f = max(f, 0.0)

    movsd  .Lc075(%rip), %xmm2
    subsd  %xmm13, %xmm2           # 0.75 - z
    divsd  %xmm14, %xmm2           # / (0.75-0.25)
    minsd  .Lone(%rip), %xmm2      # fz = min(fz, 1.0)

    movsd  \off+64(%r9), %xmm3     # Q(ii+1,VELX)
    movsd  \off-48(%r9), %xmm4     # Q(ii-1,VELX)
    comisd %xmm4, %xmm3
    jb     1f
    movsd  .Lone(%rip), %xmm1      # f = 1.0
    jmp    2f
1:
    maxsd  %xmm2, %xmm1            # f = max(f, fz)
2:
    minsd  %xmm1, %xmm0            # m = min(m, f)
    .endm

    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    test   %rdi, %rdi
    jle    .Ldone

    lea    168(%rsi), %r9          # r9 = base address of Q(0,0)

    movsd  .Lc085(%rip), %xmm15
    subsd  .Lc075(%rip), %xmm15    # xmm15 = 0.85 - 0.75  (kept constant)

    movsd  .Lc075(%rip), %xmm14
    subsd  .Lc025(%rip), %xmm14    # xmm14 = 0.75 - 0.25  (kept constant)

    mov    %rdi, %rcx              # loop counter = n
.Lloop:
    movsd  .Lone(%rip), %xmm0      # m = 1.0

    DO_II -56                      # ii = i-1
    DO_II 0                        # ii = i
    DO_II 56                       # ii = i+1

    movsd  %xmm0, (%rdx)
    add    $56, %r9
    add    $8, %rdx
    dec    %rcx
    jnz    .Lloop

.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lthresh:
    .double 1e-99
