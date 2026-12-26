.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# q cell layout: 7 doubles per cell: density, u, v, w, p, gamma, e
# cell index i (-3..n+2) stored at q + 7*(i+3)*8 bytes = q + (i+3)*56
#
# helper: given cell index j (as integer, register), compute pointer:
#   addr(j) = q + (j+3)*56
#
# We need p[j], gamma[j], p[j+1],p[j-1],p[j+2],p[j-2], u[j+1],u[j-1]
# offsets within a cell (8 bytes each):
#   density:0  u:8  v:16  w:24  p:32  gamma:40  e:48

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    # We'll compute f(j) for a range of j as needed, but simplest: for each i in [0,n-1],
    # loop j = i-1, i, i+1, compute f(j), take min with m starting at 1.0
    #
    # Precompute constants in xmm registers (reload each time via memory constants).

    xorq    %rcx, %rcx          # rcx = i, loop counter

.Louter:
    # m = 1.0
    movsd   .Lone(%rip), %xmm15   # m

    movq    %rcx, %r8           # r8 = i
    decq    %r8                  # r8 = i-1, start j

    movq    $3, %r9              # loop 3 times
.Linner:
    # compute f for j = r8
    # addr(j) = rsi + (j+3)*56
    movq    %r8, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    %rsi, %rax           # rax = &q[j]  (base pointer for cell j)

    # p[j] at rax+32, gamma[j] at rax+40
    movsd   32(%rax), %xmm0      # p_j
    movsd   40(%rax), %xmm1      # gamma_j

    # p[j+1] at rax+56+32, p[j-1] at rax-56+32
    movsd   88(%rax), %xmm2      # p_{j+1}
    movsd   -24(%rax), %xmm3     # p_{j-1}  (32-56 = -24)

    # d1 = |p[j+1]-p[j-1]|
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    andpd   .Labsmask(%rip), %xmm4   # xmm4 = d1

    # p[j+2] at rax+112+32=144, p[j-2] at rax-112+32=-80
    movsd   144(%rax), %xmm5     # p_{j+2}
    movsd   -80(%rax), %xmm6     # p_{j-2}
    subsd   %xmm6, %xmm5
    andpd   .Labsmask(%rip), %xmm5   # xmm5 = d2

    # beta = d1 / max(d2, 1e-99)
    movsd   .Ltiny(%rip), %xmm7
    maxsd   %xmm5, %xmm7         # xmm7 = max(d2,1e-99)
    movapd  %xmm4, %xmm8
    divsd   %xmm7, %xmm8         # xmm8 = beta

    # z = d1 / (gamma_j * p_j)
    movapd  %xmm1, %xmm9
    mulsd   %xmm0, %xmm9         # gamma_j * p_j
    movapd  %xmm4, %xmm10
    divsd   %xmm9, %xmm10        # xmm10 = z

    # f = clamp((0.85 - beta)/0.10, 0, 1)
    movsd   .L085(%rip), %xmm11
    subsd   %xmm8, %xmm11        # 0.85 - beta
    mulsd   .Linv010(%rip), %xmm11  # /(0.85-0.75)
    xorpd   %xmm12, %xmm12
    maxsd   %xmm12, %xmm11       # max(0, ...)
    movsd   .Lone(%rip), %xmm12
    minsd   %xmm12, %xmm11       # min(1, ...)  -> f in xmm11

    # u[j+1] at rax+56+8=64, u[j-1] at rax-56+8=-48
    movsd   64(%rax), %xmm13     # u_{j+1}
    movsd   -48(%rax), %xmm14    # u_{j-1}
    comisd  %xmm14, %xmm13       # compare u[j+1] vs u[j-1]
    jae     .Lelsebranch

    # u[j+1] < u[j-1]: f = max(f, clamp((0.75-z)/0.5,0,1))
    movsd   .L075(%rip), %xmm1
    subsd   %xmm10, %xmm1        # 0.75 - z
    mulsd   .Linv050(%rip), %xmm1  # /(0.75-0.25)
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    movsd   .Lone(%rip), %xmm2
    minsd   %xmm2, %xmm1          # clamped value
    maxsd   %xmm1, %xmm11         # f = max(f, that)
    jmp     .Lfdone

.Lelsebranch:
    movsd   .Lone(%rip), %xmm11   # f = 1

.Lfdone:
    # m = min(m, f)
    minsd   %xmm11, %xmm15

    incq    %r8
    decq    %r9
    jnz     .Linner

    # store flat[i] = m
    movsd   %xmm15, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Louter

.Ldone:
    ret

.size spark_flattening, .-spark_flattening

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.L085:
    .double 0.85
.L075:
    .double 0.75
.Linv010:
    .double 10.0        # 1/(0.85-0.75) = 1/0.10 = 10
.Linv050:
    .double 2.0          # 1/(0.75-0.25) = 1/0.50 = 2
