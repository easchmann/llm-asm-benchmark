    .text
    .globl  ni_flattening
    .type   ni_flattening, @function

# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# Q(i,v) = q[7*(i+2)+v]  ->  byte offset from q + 56*i is  112 + 8*v
# Used offsets relative to r8 = q + 56*i (i.e. cell i-2 base):
#   Q(i-2,PRES) = +32     Q(i-1,PRES) = +88
#   Q(i,  VELX) = +120    Q(i,  PRES) = +144    Q(i,GAMC) = +152
#   Q(i+1,VELX) = +176    Q(i+1,PRES) = +200    Q(i+2,PRES) = +256

ni_flattening:
    test    %rdi, %rdi
    jle     .Ldone

    # Hoist constants into registers
    movaps  .Labsmask(%rip), %xmm15     # 0x7fff... (abs)
    movsd   .Lone(%rip),   %xmm8        # 1.0
    movsd   .Lc085(%rip),  %xmm9        # 0.85
    movsd   .Lc075(%rip),  %xmm10       # 0.75
    movsd   .Lc010(%rip),  %xmm11       # 0.10
    movsd   .Ltiny(%rip),  %xmm12       # 1e-99
    xorpd   %xmm13, %xmm13              # 0.0
    movsd   .Lhalf(%rip),  %xmm14       # 0.50

    xorl    %ecx, %ecx                  # i = 0
    movq    %rsi, %r8                   # r8 = q + 56*i

.Lloop:
    # dp = |P(i+1) - P(i-1)|
    movsd   200(%r8), %xmm0
    subsd   88(%r8),  %xmm0
    andpd   %xmm15, %xmm0               # dp

    # denom = max(|P(i+2) - P(i-2)|, 1e-99)
    movsd   256(%r8), %xmm1
    subsd   32(%r8),  %xmm1
    andpd   %xmm15, %xmm1               # dp2
    maxsd   %xmm12, %xmm1

    # b = dp / denom
    movaps  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                # b

    # z = dp / (gamma(i) * pres(i))
    movsd   152(%r8), %xmm3             # gamma(i)
    mulsd   144(%r8), %xmm3             # gamma(i) * pres(i)
    divsd   %xmm3, %xmm0                # z

    # a = clamp((0.85 - b) / 0.10, 0, 1)
    movaps  %xmm9, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm11, %xmm5
    minsd   %xmm8, %xmm5
    maxsd   %xmm13, %xmm5               # a

    # if (vx(i+1) < vx(i)) -> flattening branch, else f = 1.0
    movsd   176(%r8), %xmm6             # vx(i+1)
    ucomisd 120(%r8), %xmm6             # compare vx(i+1) : vx(i)
    jae     .Lflatone                   # CF=0  <=>  vx(i+1) >= vx(i)

    # fz = min((0.75 - z) / 0.50, 1.0)
    movaps  %xmm10, %xmm7
    subsd   %xmm0, %xmm7
    divsd   %xmm14, %xmm7
    minsd   %xmm8, %xmm7                # fz

    # f = max(a, fz); flat[i] = min(f, 1.0)
    maxsd   %xmm7, %xmm5
    minsd   %xmm8, %xmm5
    movsd   %xmm5, (%rdx,%rcx,8)
    jmp     .Lnext

.Lflatone:
    movsd   %xmm8, (%rdx,%rcx,8)        # flat[i] = 1.0

.Lnext:
    addq    $56, %r8
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc010:
    .double 0.1
.Ltiny:
    .double 1e-99
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
