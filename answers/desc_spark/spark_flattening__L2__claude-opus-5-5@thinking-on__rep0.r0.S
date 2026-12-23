        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

# void spark_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat

# FCOMP ptr, out : compute f_j for the cell pointed to by \ptr into \out
        .macro FCOMP ptr, out
        vmovsd  88(\ptr), %xmm0
        vsubsd  -24(\ptr), %xmm0, %xmm0
        vandpd  %xmm8, %xmm0, %xmm0          # dp = |p_{j+1}-p_{j-1}|
        vmovsd  144(\ptr), %xmm1
        vsubsd  -80(\ptr), %xmm1, %xmm1
        vandpd  %xmm8, %xmm1, %xmm1          # |p_{j+2}-p_{j-2}|
        vmaxsd  %xmm9, %xmm1, %xmm1          # max(eta, .)
        vdivsd  %xmm1, %xmm0, %xmm1          # b = dp / max
        vsubsd  %xmm1, %xmm10, %xmm1         # 0.85 - b
        vdivsd  %xmm12, %xmm1, %xmm1         # /(0.85-0.75)
        vminsd  %xmm13, %xmm1, %xmm1         # min(1, .)
        vmaxsd  %xmm14, %xmm1, %xmm1         # a = max(0, .)
        vmovsd  40(\ptr), %xmm2              # gamma
        vmulsd  32(\ptr), %xmm2, %xmm2       # gamma * p
        vdivsd  %xmm2, %xmm0, %xmm2          # Z = dp / (gamma p)
        vsubsd  %xmm2, %xmm11, %xmm2         # 0.75 - Z
        vdivsd  %xmm15, %xmm2, %xmm2         # /(0.75-0.25)
        vminsd  %xmm13, %xmm2, %xmm2         # min(1, .)
        vmaxsd  %xmm2, %xmm1, %xmm1          # max(a, .)
        vmovsd  64(\ptr), %xmm3              # u_{j+1}
        vcmpltsd -48(\ptr), %xmm3, %xmm3     # u_{j+1} < u_{j-1}
        vblendvpd %xmm3, %xmm1, %xmm13, \out # mask ? f : 1
        .endm

spark_flattening:
        vmovsd  .Labsmask(%rip), %xmm8
        vmovsd  .Leta(%rip), %xmm9
        vmovsd  .Lc085(%rip), %xmm10
        vmovsd  .Lc075(%rip), %xmm11
        vsubsd  %xmm11, %xmm10, %xmm12       # 0.85 - 0.75
        vmovsd  .Lone(%rip), %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14       # 0.0
        vmovsd  .Lc025(%rip), %xmm15
        vsubsd  %xmm15, %xmm11, %xmm15       # 0.75 - 0.25

        leaq    112(%rsi), %rax              # cell j = -1 : q + 56*2
        FCOMP   %rax, %xmm4                  # f_{-1}
        addq    $56, %rax
        FCOMP   %rax, %xmm5                  # f_0

        xorl    %ecx, %ecx
.Lloop:
        addq    $56, %rax
        FCOMP   %rax, %xmm6                  # f_{i+1}
        vminsd  %xmm5, %xmm4, %xmm7
        vminsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm7, (%rdx,%rcx,8)
        vmovapd %xmm5, %xmm4
        vmovapd %xmm6, %xmm5
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

        vzeroupper
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Leta:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc075:
        .double 0.75
.Lc025:
        .double 0.25
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
