# void spark_flattening(long n, const double *q, double *flat)
#
# q holds n+6 cells (indices -3..n+2), 7 doubles per cell:
#   DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
# Q(i,v) = q[7*(i+3)+v]
#
# For each i in [0,n): compute min over ii in {i-1,i,i+1} of f(ii), store in flat[i]

.text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    # rbx = i loop counter (0..n-1)
    xorq    %rbx, %rbx

    # Precompute base pointer adjustment: Q(i,v) = q[7*(i+3)+v]
    # We'll compute address as rsi + (ii+3)*56 + v*8

.Louter:
    # m = 1.0
    movsd   .Lone(%rip), %xmm8   # xmm8 = m

    # ii loop: i-1, i, i+1
    leaq    -1(%rbx), %r8        # r8 = ii = i-1
    movq    $3, %r9              # counter for 3 iterations

.Linner:
    # Compute (ii+3)*56 as base offset index for cell ii
    # addr(ii, v) = rsi + (ii+3)*56 + v*8

    leaq    3(%r8), %r10
    imulq   $56, %r10, %r10
    addq    %rsi, %r10           # r10 = &Q(ii,0)

    # Q(ii+1,PRES) = *(r10 + 56 + 4*8) = r10+88
    # Q(ii-1,PRES) = *(r10 - 56 + 32) = r10-24
    movsd   88(%r10), %xmm0      # Q(ii+1,PRES)
    movsd   -24(%r10), %xmm1     # Q(ii-1,PRES)
    subsd   %xmm1, %xmm0         # dp
    movsd   %xmm0, %xmm2         # keep dp
    movapd  %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3  # ad = |dp|

    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    # Q(ii+2,PRES) = r10 + 112 + 32 = r10+144
    # Q(ii-2,PRES) = r10 - 112 + 32 = r10-80
    movsd   144(%r10), %xmm4
    movsd   -80(%r10), %xmm5
    subsd   %xmm5, %xmm4          # dp2
    movapd  %xmm4, %xmm6
    andpd   .Labsmask(%rip), %xmm6  # ad2 = |dp2|

    # ad2 = max(ad2, 1e-99)
    movsd   .Ltiny(%rip), %xmm7
    maxsd   %xmm7, %xmm6

    # beta = ad / ad2
    movapd  %xmm3, %xmm0
    divsd   %xmm6, %xmm0          # xmm0 = beta

    # z = ad / (Q(ii,GAMC) * Q(ii,PRES))
    movsd   40(%r10), %xmm1       # GAMC = v=5 -> offset 40
    movsd   32(%r10), %xmm4       # PRES = v=4 -> offset 32
    mulsd   %xmm4, %xmm1          # gamc*pres
    movapd  %xmm3, %xmm5
    divsd   %xmm1, %xmm5          # xmm5 = z

    # f = (0.85 - beta)/(0.85-0.75)
    movsd   .L085(%rip), %xmm1
    subsd   %xmm0, %xmm1          # 0.85 - beta
    mulsd   .Linv010(%rip), %xmm1 # f (dividing by 0.10 = mult by 10)

    # f = min(f, 1.0)
    movsd   .Lone(%rip), %xmm0
    minsd   %xmm0, %xmm1
    # f = max(f, 0.0)
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm1          # xmm1 = f

    # compare Q(ii+1,VELX) < Q(ii-1,VELX)
    # VELX v=1 offset 8
    # Q(ii+1,VELX) = r10+56+8 = r10+64
    # Q(ii-1,VELX) = r10-56+8 = r10-48
    movsd   64(%r10), %xmm0
    movsd   -48(%r10), %xmm2
    comisd  %xmm2, %xmm0          # compare velx_p1 vs velx_m1
    jb      .Lbranch_true
    # else: f = 1.0
    movsd   .Lone(%rip), %xmm1
    jmp     .Lafterif

.Lbranch_true:
    # fz = (0.75 - z)/(0.75-0.25) = (0.75-z)*2.0
    movsd   .L075(%rip), %xmm2
    subsd   %xmm5, %xmm2          # 0.75 - z
    mulsd   .Ltwo(%rip), %xmm2    # fz

    # fz = min(fz, 1.0)
    movsd   .Lone(%rip), %xmm0
    minsd   %xmm0, %xmm2          # xmm2 = fz

    # f = max(f, fz)
    maxsd   %xmm2, %xmm1

.Lafterif:
    # m = min(m, f)
    minsd   %xmm1, %xmm8

    incq    %r8
    decq    %r9
    jnz     .Linner

    # store flat[i] = m
    movsd   %xmm8, (%rdx, %rbx, 8)

    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Louter

.Ldone:
    ret

.size spark_flattening, .-spark_flattening

.section .rodata
.align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

.align 8
.Lone:
    .double 1.0
.Ltwo:
    .double 2.0
.Ltiny:
    .double 1e-99
.L085:
    .double 0.85
.L075:
    .double 0.75
.Linv010:
    .double 10.0
