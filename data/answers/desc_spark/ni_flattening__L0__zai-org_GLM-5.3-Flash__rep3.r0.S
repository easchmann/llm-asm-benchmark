# ni_flattening: per-cell shock/flattening detector
# void ni_flattening(long n, const double *q, double *flat)
# System V AMD64: rdi = n, rsi = q, rdx = flat

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    test  %rdi, %rdi
    jle   .Ldone

    mov   %rdi, %rcx            # rcx = remaining cells
    xor   %r8d, %r8d            # r8  = byte offset of cell i's struct start (q + 56*i)
                                # (struct base q; cell i struct begins at q + 56*i bytes,
                                #  since cell -2 started at offset 0)

.Lloop:
    # ---- dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| ----
    # Q(i+2,PRES) = q[7*(i+4)+4] -> byte 56*i + 28*8 + 32 = 256
    # Q(i-2,PRES) = q[7*i+4]     -> byte 56*i + 32
    movsd  256(%rsi,%r8,1), %xmm0
    subsd   32(%rsi,%r8,1), %xmm0
    andpd  .Labsmask(%rip),  %xmm0          # |dp2|

    # ---- dp = |Q(i+1,PRES) - Q(i-1,PRES)| ----
    # Q(i+1,PRES) = q[7*(i+3)+4] -> byte 200
    # Q(i-1,PRES) = q[7*(i+1)+4] -> byte 88
    movsd  200(%rsi,%r8,1), %xmm1
    subsd   88(%rsi,%r8,1), %xmm1
    andpd  .Labsmask(%rip),  %xmm1          # |dp|
    movapd %xmm1, %xmm3                     # save dp for z computation

    # ---- b = dp / max(dp2, 1e-99) ----
    movsd  .Lie99(%rip), %xmm2
    maxsd  %xmm2, %xmm0                     # dp2 > 1e-99 ? dp2 : 1e-99
    divsd  %xmm0, %xmm1                     # xmm1 = b

    # ---- z = dp / (GAMC(i)*PRES(i)) ----
    # Q(i,GAMC)  = q[7*(i+2)+5] -> byte 152
    # Q(i,PRES)  = q[7*(i+2)+4] -> byte 144
    movsd  152(%rsi,%r8,1), %xmm4
    mulsd  144(%rsi,%r8,1), %xmm4           # gamma * pressure
    movapd %xmm3, %xmm5
    divsd  %xmm4, %xmm5                     # xmm5 = z

    # ---- a = clamp((0.85 - b) / 0.10, 0, 1) ----
    movsd  .Lc085(%rip), %xmm6
    subsd  %xmm1, %xmm6                     # 0.85 - b
    divsd  .Lc010(%rip), %xmm6              # / 0.10
    minsd  .Lone(%rip),  %xmm6              # a < 1 ? a : 1
    maxsd  .Lzero(%rip), %xmm6              # a > 0 ? a : 0

    # ---- if (Q(i+1,VELX) < Q(i,VELX)) ----
    # Q(i+1,VELX) = q[7*(i+3)+1] -> byte 176
    # Q(i,VELX)   = q[7*(i+2)+1] -> byte 120
    movsd  176(%rsi,%r8,1), %xmm7
    comisd 120(%rsi,%r8,1), %xmm7           # compare velx(i+1) with velx(i)
    jae    .Lnojump                         # not less -> f = 1.0

    # fz = min((0.75 - z) / 0.50, 1.0)
    movsd  .Lc075(%rip), %xmm2
    subsd  %xmm5, %xmm2                     # 0.75 - z
    divsd  .Lc050(%rip), %xmm2              # / 0.50
    minsd  .Lone(%rip),  %xmm2              # fz < 1 ? fz : 1
    maxsd  %xmm2, %xmm6                     # f = a > fz ? a : fz

.Lnojump:
    minsd  .Lone(%rip), %xmm6               # flat = f < 1 ? f : 1
    movsd  %xmm6, (%rdx)

    add    $8,  %rdx                        # advance flat
    add    $56, %r8                         # advance to next cell struct
    dec    %rcx
    jne    .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

# ---- constants ----
    .section .rodata
    .balign 16
.Labsmask:                              # abs-mask for andpd (needs 16B alignment)
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50
.Lie99:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
