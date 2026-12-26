# spark_flattening -- GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
#
# void spark_flattening(long n, const double *q, double *flat)
#   %rdi = n, %rsi = q, %rdx = flat
#
# Q(i,v) = q[7*(i+3)+v]   -> byte offset of Q(i,0) from q is 56*i + 168
#
# Field byte offsets within a cell record (7 doubles = 56 bytes per cell):
#   DENS=0, VELX=8, VELY=16, VELZ=24, PRES=32, GAMC=40, RHOE=48
#
# Relative to &Q(ii,0) (r9 below):
#   Q(ii+1, PRES) ->  56 + 32 =  88
#   Q(ii-1, PRES) -> -56 + 32 = -24
#   Q(ii+2, PRES) -> 112 + 32 = 144
#   Q(ii-2, PRES) ->-112 + 32 = -80
#   Q(ii,   GAMC) ->            40
#   Q(ii,   PRES) ->            32
#   Q(ii+1, VELX) ->  56 +  8 =  64
#   Q(ii-1, VELX) -> -56 +  8 = -48

    .text
    .globl  spark_flattening
    .p2align 4
spark_flattening:
    leaq    168(%rsi), %r8              # r8 = &Q(0,0); advanced by 56 each i
    movsd   .Lc085(%rip), %xmm12        # 0.85
    movsd   .Lc075(%rip), %xmm11        # 0.75
    movsd   .Lc025(%rip), %xmm10        # 0.25
    movsd   .Lcone(%rip), %xmm13        # 1.0
    movsd   .Lczero(%rip), %xmm14       # 0.0
    movsd   .Lceps(%rip), %xmm15        # 1e-99
    movsd   .Lcabs(%rip), %xmm9         # |x| mask 0x7fffffffffffffff
    xorl    %ecx, %ecx                  # i = 0
.Louter:
    movapd  %xmm13, %xmm0               # m = 1.0
    xorl    %r10d, %r10d                # inner index 0..2, ii = i-1+idx
.Linner:
    leaq    -1(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r8,%rax), %r9             # r9 = &Q(ii,0)

    # dp  = Q(ii+1, PRES) - Q(ii-1, PRES)
    movsd   88(%r9), %xmm1
    subsd   -24(%r9), %xmm1
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movsd   144(%r9), %xmm2
    subsd   -80(%r9), %xmm2
    andpd   %xmm9, %xmm1                # ad  = |dp|
    andpd   %xmm9, %xmm2                # ad2 = |dp2|
    maxsd   %xmm15, %xmm2               # ad2 = ad2 > 1e-99 ? ad2 : 1e-99
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3                # beta = ad / ad2
    movapd  %xmm12, %xmm4
    subsd   %xmm3, %xmm4                # 0.85 - beta
    movapd  %xmm12, %xmm5
    subsd   %xmm11, %xmm5               # 0.85 - 0.75 (rounded exactly as in C)
    divsd   %xmm5, %xmm4                # f
    minsd   %xmm13, %xmm4               # f = f < 1.0 ? f : 1.0
    maxsd   %xmm14, %xmm4               # f = f > 0.0 ? f : 0.0

    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movsd   40(%r9), %xmm2
    mulsd   32(%r9), %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3

    # velocity comparison: Q(ii+1, VELX) < Q(ii-1, VELX)?
    movsd   64(%r9), %xmm5
    comisd  -48(%r9), %xmm5
    jp      .Lelse                      # unordered -> "else" (C semantics)
    jae     .Lelse                      # velx(ii+1) >= velx(ii-1) -> else

    # true branch: velx decreasing
    movapd  %xmm11, %xmm5
    subsd   %xmm3, %xmm5                # 0.75 - z
    movapd  %xmm11, %xmm2
    subsd   %xmm10, %xmm2               # 0.75 - 0.25
    divsd   %xmm2, %xmm5                # fz
    minsd   %xmm13, %xmm5               # fz = fz < 1.0 ? fz : 1.0
    maxsd   %xmm5, %xmm4                # f = f > fz ? f : fz
    jmp     .Lmerge
.Lelse:
    movapd  %xmm13, %xmm4               # f = 1.0
.Lmerge:
    minsd   %xmm4, %xmm0                # m = m < f ? m : f
    incl    %r10d
    cmpl    $3, %r10d
    jne     .Linner

    movsd   %xmm0, (%rdx)               # flat[i] = m
    addq    $8, %rdx
    addq    $56, %r8
    incl    %ecx
    cmpq    %rdi, %rcx
    jl      .Louter
    ret

    .section .rodata
    .align 8
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc025:  .double 0.25
.Lcone:  .double 1.0
.Lczero: .double 0.0
.Lceps:  .double 1e-99
.Lcabs:  .quad   0x7fffffffffffffff
