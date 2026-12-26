    .text
    .globl spark_flattening
    .type spark_flattening, @function

# void spark_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# f(ii) depends only on cell ii's local neighbourhood, and
#   flat[i] = min(1.0, f(i-1), f(i), f(i+1)).
# Sweep ii from -1 to n keeping a 3-deep sliding window of f values and
# emit flat[ii-1] as soon as f(ii) becomes available, so each f is
# computed once instead of three times.

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  .Lone(%rip),    %xmm8     # 1.0
    vmovsd  .Ltiny(%rip),   %xmm9     # 1e-99
    vmovsd  .Lc085(%rip),   %xmm10    # 0.85
    vmovsd  .Lden085(%rip), %xmm11    # 0.85 - 0.75, rounded as in double
    vmovsd  .Lc075(%rip),   %xmm12    # 0.75
    vmovsd  .Ltwo(%rip),    %xmm13    # 1/(0.75 - 0.25), exact
    vxorpd  %xmm14, %xmm14, %xmm14    # 0.0

    movq    $-1, %r8                  # ii
    leaq    168(%rsi), %r9            # &Q(0,DENS) = q + 7*G*8

    vmovapd %xmm8, %xmm5              # f(ii-2) seed
    vmovapd %xmm8, %xmm6              # f(ii-1) seed
    vmovapd %xmm8, %xmm7              # f(ii)   seed

    xorl    %ecx, %ecx                # i, output index

.Lloop:
    movq    %r8, %rax
    imulq   $56, %rax, %rax
    addq    %r9, %rax                 # rax = &Q(ii,DENS)

    # dp = P(ii+1) - P(ii-1),  dp2 = P(ii+2) - P(ii-2)
    vmovsd  88(%rax),  %xmm0
    vsubsd  -24(%rax), %xmm0, %xmm0
    vmovsd  144(%rax), %xmm1
    vsubsd  -80(%rax), %xmm1, %xmm1

    vandpd  .Labsmask(%rip), %xmm0, %xmm0     # ad  = |dp|
    vandpd  .Labsmask(%rip), %xmm1, %xmm1     # ad2 = |dp2|

    # beta = ad / max(ad2, 1e-99)
    vmaxsd  %xmm9, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2               # beta

    # f = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
    vsubsd  %xmm2, %xmm10, %xmm3
    vdivsd  %xmm11, %xmm3, %xmm3
    vminsd  %xmm8,  %xmm3, %xmm3
    vmaxsd  %xmm14, %xmm3, %xmm3

    # if (VELX(ii+1) < VELX(ii-1)) { f = max(f, fz) } else { f = 1.0 }
    vmovsd  64(%rax),  %xmm4                  # VELX(ii+1)
    vmovsd  -48(%rax), %xmm15                 # VELX(ii-1)
    vcomisd %xmm4, %xmm15
    jbe     .Lflat_one                        # !(VELX(ii+1) < VELX(ii-1))

    # z = ad / (GAMC(ii) * PRES(ii))
    vmovsd  40(%rax), %xmm2
    vmulsd  32(%rax), %xmm2, %xmm2
    vdivsd  %xmm2, %xmm0, %xmm2               # z

    # fz = min((0.75 - z) / 0.5, 1.0);  f = max(f, fz)
    vsubsd  %xmm2, %xmm12, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vminsd  %xmm8,  %xmm2, %xmm2
    vmaxsd  %xmm2,  %xmm3, %xmm3
    jmp     .Lhave_f

.Lflat_one:
    vmovapd %xmm8, %xmm3

.Lhave_f:
    vmovapd %xmm6, %xmm5
    vmovapd %xmm7, %xmm6
    vmovapd %xmm3, %xmm7

    cmpq    $1, %r8
    jl      .Lnext
    vminsd  %xmm5, %xmm6, %xmm0
    vminsd  %xmm7, %xmm0, %xmm0
    vminsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rcx,8)
    incq    %rcx

.Lnext:
    incq    %r8
    cmpq    %rdi, %r8
    jle     .Lloop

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
.Lc085:
    .double 0.85
.Lden085:
    .double 0.09999999999999997779553950749686919152736663818359375
.Lc075:
    .double 0.75
.Ltwo:
    .double 2.0

    .section .note.GNU-stack,"",@progbits
