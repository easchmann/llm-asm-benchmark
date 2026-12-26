# void ni_flattening(long n, const double *q, double *flat)
# n    -> %rdi
# q    -> %rsi
# flat -> %rdx
#
# q layout (7 doubles per cell, cells -2 .. n+1):
#   0: density  1: vx  2: vy  3: vz  4: pressure  5: gamma  6: e
#
# Register pointer %rcx tracks &q[7*(i+2)+4] (pressure of cell i), so:
#   p[i]    = [rcx]       p[i+1]  = [rcx+56]    p[i-1]  = [rcx-56]
#   p[i+2]  = [rcx+112]   p[i-2]  = [rcx-112]
#   u[i]    = [rcx-24]    u[i+1]  = [rcx+32]
#   gamma[i]= [rcx+8]

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    test    %rdi, %rdi
    jle     .Ldone
    lea     144(%rsi), %rcx         # &p[i], i = 0

.Lloop:
    # d1 = |p[i+1] - p[i-1]|
    movsd   56(%rcx), %xmm0
    subsd   -56(%rcx), %xmm0
    andpd   .Labs(%rip), %xmm0      # xmm0 = d1 >= 0

    # d2 = |p[i+2] - p[i-2]|
    movsd   112(%rcx), %xmm1
    subsd   -112(%rcx), %xmm1
    andpd   .Labs(%rip), %xmm1      # xmm1 = d2 >= 0
    maxsd   .Leps(%rip), %xmm1      # max(d2, 1e-99)

    # b = d1 / max(d2, 1e-99)
    movaps  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # xmm2 = b

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   .Lp85(%rip), %xmm3
    subsd   %xmm2, %xmm3            # 0.85 - b
    divsd   .Lp10(%rip), %xmm3
    minsd   .Lone(%rip), %xmm3
    maxsd   .Lzero(%rip), %xmm3     # xmm3 = a

    # z = d1 / (gamma[i] * p[i])
    movsd   8(%rcx), %xmm4          # gamma[i]
    mulsd   (%rcx), %xmm4           # gamma[i] * p[i]
    divsd   %xmm4, %xmm0            # xmm0 = z

    # min(1, (0.75 - z) / 0.50)
    movsd   .Lp75(%rip), %xmm5
    subsd   %xmm0, %xmm5            # 0.75 - z
    divsd   .Lhalf(%rip), %xmm5
    minsd   .Lone(%rip), %xmm5      # xmm5 = min(1, (0.75 - z)/0.50)

    # f = 1;  if (u[i+1] < u[i]) f = max(a, xmm5)
    movsd   .Lone(%rip), %xmm6
    movsd   32(%rcx), %xmm7         # u[i+1]
    comisd  -24(%rcx), %xmm7        # compare u[i+1] vs u[i]
    jae     .Lkeep                  # u[i+1] >= u[i]  ->  f = 1
    movsd   %xmm3, %xmm6            # f = a
    maxsd   %xmm5, %xmm6            # f = max(a, min(1, (0.75 - z)/0.50))
.Lkeep:
    minsd   .Lone(%rip), %xmm6      # flat[i] = min(1, f)
    movsd   %xmm6, (%rdx)

    add     $8, %rdx
    add     $56, %rcx
    dec     %rdi
    jne     .Lloop
.Ldone:
    ret
    .size   ni_flattening, . - ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad   0x7fffffffffffffff      # |x| mask (low lane)
    .quad   0x7fffffffffffffff      # |x| mask (high lane)
.Leps:  .double 1e-99
.Lp85:  .double 0.85
.Lp75:  .double 0.75
.Lp10:  .double 0.10
.Lhalf: .double 0.50
.Lone:  .double 1.0
.Lzero: .double 0.0
