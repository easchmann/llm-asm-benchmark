# ni_flattening: per-cell shock/flattening detector
# void ni_flattening(long n, const double *q, double *flat)
# System V AMD64: rdi = n, rsi = q, rdx = flat
#
# Bug fixed: when Q(i+1,VELX) >= Q(i,VELX), f must be 1.0 (not a).

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    test  %rdi, %rdi
    jle   .Ldone

    mov   %rdi, %rcx            # rcx = remaining cells
    xor   %r8d, %r8d            # r8  = byte offset of cell i's struct start (q + 56*i)

.Lloop:
    # ---- dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| ----
    # Q(i+2,PRES) -> byte 56*i + 256
    # Q(i-2,PRES) -> byte 56*i + 32
    movsd  256(%rsi,%r8,1), %xmm0
    subsd   32(%rsi,%r8,1), %xmm0
    andpd  .Labsmask(%rip),  %xmm0          # |dp2|

    # ---- dp = |Q(i+1,PRES) - Q(i-1,PRES)| ----
    # Q(i+1,PRES) -> byte 200
    # Q(i-1,PRES) -> byte 88
    movsd  200(%rsi,%r8,1), %xmm1
    subsd   88(%rsi,%r8,1), %xmm1
    andpd  .Labsmask(%rip),  %xmm1          # |dp|
    movapd %xmm1, %xmm3                     # save dp for z computation

    # ---- b = dp / max(dp2, 1e-99) ----
    movsd  .Lie99(%rip), %xmm2
    maxsd  %xmm2, %xmm0
    divsd  %xmm0, %xmm1                     # xmm1 = b

    # ---- z = dp / (GAMC(i)*PRES(i)) ----
    # GAMC -> byte 152, PRES -> byte 144
    movsd  152(%rsi,%r8,1), %xmm4
    mulsd  144(%rsi,%r8,1), %xmm4           # gamma * pressure
    movapd %xmm3, %xmm5
    divsd  %xmm4, %xmm5                     # xmm5 = z

    # ---- a = clamp((0.85 - b) / 0.10, 0, 1) ----
    movsd  .Lc085(%rip), %xmm6
    subsd  %xmm1, %xmm6                     # 0.85 - b
    divsd  .Lc010(%rip), %xmm6              # / 0.10
    minsd  .Lone(%rip),  %xmm6              # min(a, 1)
    maxsd  .Lzero(%rip), %xmm6              # max(..., 0); xmm6 = a

    # ---- if (Q(i+1,VELX) < Q(i,VELX)) ----
    # VELX(i+1) -> byte 176, VELX(i) -> byte 120
    movsd  176(%rsi,%r8,1), %xmm7
    comisd 120(%rsi,%r8,1), %xmm7           # compare velx(i+1) with velx(i)
    jae    .Lf_is_one                       # not less -> f = 1.0

    # fz = min((0.75 - z) / 0.50, 1.0)
    movsd  .Lc075(%rip), %xmm2
    subsd  %xmm5, %xmm2                     # 0.75 - z
    divsd  .Lc050(%rip), %xmm2              # / 0.50
    minsd  .Lone(%rip),  %xmm2              # fz = min(fz, 1)
    maxsd  %xmm2, %xmm6                     # f = max(a, fz)
    jmp    .Lstore

.Lf_is_one:
    movsd  .Lone(%rip), %xmm6               # f = 1.0

.Lstore:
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
.Labsmask:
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
