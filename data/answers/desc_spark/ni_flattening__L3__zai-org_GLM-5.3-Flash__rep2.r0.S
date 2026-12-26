# ni_flattening: Quirk-style shock flattening for cell i in [0, n)
#
# void ni_flattening(long n, const double *q, double *flat)
#
# q layout (7 doubles per cell, cells -2 .. n+1):
#   [0] density, [1] vx, [2] vy, [3] vz, [4] pressure, [5] gamma, [6] internal energy
#   value v of cell i is q[7*(i+2)+v]
#
# For each cell i:
#   d      = |p[i+1] - p[i-1]|
#   b      = d / max(|p[i+2] - p[i-2]|, 1e-99)
#   z      = d / (gamma_i * p_i)
#   if vx[i+1] < vx[i]:
#       a        = clamp((0.85 - b) / 0.10, 0, 1)
#       c        = min(1, (0.75 - z) / 0.50)
#       flat[i]  = min(1, max(a, c))
#   else:
#       flat[i] = 1

    .section .rodata
    .align 16
.Labs:                              # mask for fabs of a double (packed, 16B aligned)
    .quad 0x7fffffffffffffff
    .quad 0
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50
.Lfuzz:
    .double 1e-99

    .text
    .globl ni_flattening
    .type  ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq  %rdi, %rcx                # loop counter
    testq %rcx, %rcx
    jle   .Ldone                    # n <= 0: nothing to do (n >= 1 guaranteed)

    # rax -> pressure of cell i  = &q[7*i + 18]  ->  q + 7*18? bytes: 18 doubles = 144 bytes
    leaq  144(%rsi), %rax

.Lloop:
    # ---- velocity test: is vx[i+1] < vx[i] ? ----
    # vx[i]   is at byte offset (7i+120)      -> rax - 24
    # vx[i+1] is at byte offset (7i+176)      -> rax + 32
    movsd 32(%rax), %xmm4          # xmm4 = vx[i+1]
    comisd -24(%rax), %xmm4        # compare vx[i+1] with vx[i]
    jae   .Lflat_one               # vx[i+1] >= vx[i]  ->  flat = 1

    # ---- d = |p[i+1] - p[i-1]| ----
    # p[i+1] -> rax + 56, p[i-1] -> rax - 56
    movsd 56(%rax), %xmm0
    subsd -56(%rax), %xmm0
    andpd .Labs(%rip), %xmm0       # xmm0 = |d|
    movapd %xmm0, %xmm3            # keep a copy of d for z

    # ---- b = d / max(|p[i+2] - p[i-2]|, 1e-99) ----
    # p[i+2] -> rax + 112, p[i-2] -> rax - 112
    movsd 112(%rax), %xmm1
    subsd -112(%rax), %xmm1
    andpd .Labs(%rip), %xmm1       # |p[i+2] - p[i-2]|
    maxsd .Lfuzz(%rip), %xmm1      # denominator, floored at 1e-99
    divsd %xmm1, %xmm0             # xmm0 = b

    # ---- a = clamp((0.85 - b) / 0.10, 0, 1) ----
    movsd .Lc085(%rip), %xmm2
    subsd %xmm0, %xmm2             # 0.85 - b
    divsd .Lc010(%rip), %xmm2      # (0.85 - b) / 0.10
    maxsd .Lzero(%rip), %xmm2      # clamp low
    minsd .Lone(%rip), %xmm2       # clamp high  -> xmm2 = a

    # ---- z = d / (gamma_i * p_i) ----
    # gamma_i -> rax + 8, p_i -> rax + 0
    movsd 8(%rax), %xmm4           # gamma_i
    mulsd (%rax), %xmm4            # gamma_i * p_i
    movapd %xmm3, %xmm0
    divsd %xmm4, %xmm0             # xmm0 = z

    # ---- c = min(1, (0.75 - z) / 0.50) ----
    movsd .Lc075(%rip), %xmm5
    subsd %xmm0, %xmm5             # 0.75 - z
    divsd .Lc050(%rip), %xmm5      # (0.75 - z) / 0.50
    minsd .Lone(%rip), %xmm5       # cap at 1    -> xmm5 = c

    # ---- flat[i] = min(1, max(a, c)) ----
    maxsd %xmm5, %xmm2             # larger of a and c
    minsd .Lone(%rip), %xmm2       # final cap at 1
    movsd %xmm2, (%rdx)
    jmp .Ladvance

.Lflat_one:
    movsd .Lone(%rip), %xmm2
    movsd %xmm2, (%rdx)

.Ladvance:
    addq $56, %rax                 # next cell's pressure (7 doubles = 56 bytes)
    addq $8,  %rdx                 # next flat element
    decq %rcx
    jnz  .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
