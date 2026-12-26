# spark_faceflux: x86-64 AT&T, System V ABI, SSE2/AVX scalar code (no FMA).
#
# Arguments:
#   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
#   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
#
# Stack frame (offsets from rsp):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
#   32 prevp[7], 96 qm[7], 160 qp[7], 224 f
#   232 UL[5], 272 UR[5], 312 FL[5], 352 FR[5]
#   480 13/12, 488 2/6, 496 -7/6, 504 11/6, 512 -1/6, 520 5/6, 528 (0.85-0.75)
#
# Callee-saved registers used: rbp = hybrid, rbx = flux, r12 = c,
#   r13 = q, r14 = n, r15 = shock

        .section .rodata
        .align 16
.LABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGN: .quad 0x8000000000000000, 0x0000000000000000
.LONE:  .double 1.0
.LTWO:  .double 2.0
.LTHREE: .double 3.0
.LFOUR: .double 4.0
.LFIVE: .double 5.0
.LSIX:  .double 6.0
.LM7:   .double -7.0
.LM1:   .double -1.0
.LELEVEN: .double 11.0
.LTWELVE: .double 12.0
.LTHIRTEEN: .double 13.0
.LHALF: .double 0.5
.LQUART: .double 0.25
.LP1:   .double 0.1
.LP3:   .double 0.3
.LP6:   .double 0.6
.LP85:  .double 0.85
.LP75:  .double 0.75
.LE36:  .double 1e-36
.LE99:  .double 1e-99

        .text
        .globl spark_faceflux
        .type spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $616, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movq    %rdi, %r14
        movq    %rsi, %r13
        movq    %rdx, %r15
        movq    %rcx, %rbp
        movq    %r8, %rbx

        # Fraction constants, computed exactly as the C compiler folds them
        movsd   .LTHIRTEEN(%rip), %xmm0
        divsd   .LTWELVE(%rip), %xmm0
        movsd   %xmm0, 480(%rsp)
        movsd   .LTWO(%rip), %xmm0
        divsd   .LSIX(%rip), %xmm0
        movsd   %xmm0, 488(%rsp)
        movsd   .LM7(%rip), %xmm0
        divsd   .LSIX(%rip), %xmm0
        movsd   %xmm0, 496(%rsp)
        movsd   .LELEVEN(%rip), %xmm0
        divsd   .LSIX(%rip), %xmm0
        movsd   %xmm0, 504(%rsp)
        movsd   .LM1(%rip), %xmm0
        divsd   .LSIX(%rip), %xmm0
        movsd   %xmm0, 512(%rsp)
        movsd   .LFIVE(%rip), %xmm0
        divsd   .LSIX(%rip), %xmm0
        movsd   %xmm0, 520(%rsp)
        movsd   .LP85(%rip), %xmm0
        subsd   .LP75(%rip), %xmm0
        movsd   %xmm0, 528(%rsp)

        movq    $-1, %r12

.Lcell:
        # ---------------- flattening(q, c) ----------------
        imulq   $56, %r12, %rax
        leaq    168(%r13,%rax), %r9          # pointer to cell c-1
        movsd   .LONE(%rip), %xmm8           # m
        movl    $3, %ecx
.Lflat:
        movsd   88(%r9), %xmm0
        subsd   -24(%r9), %xmm0              # dp
        movsd   144(%r9), %xmm1
        subsd   -80(%r9), %xmm1              # dp2
        andpd   .LABS(%rip), %xmm0           # ad
        andpd   .LABS(%rip), %xmm1           # ad2
        maxsd   .LE99(%rip), %xmm1           # ad2 > 1e-99 ? ad2 : 1e-99
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                 # beta
        movsd   40(%r9), %xmm3
        mulsd   32(%r9), %xmm3               # gamc*pres
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                 # z
        movsd   .LP85(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   528(%rsp), %xmm5             # f
        minsd   .LONE(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5
        movsd   -48(%r9), %xmm6              # velx(ii-1)
        ucomisd 64(%r9), %xmm6               # velx(ii-1) > velx(ii+1) ?
        ja      .Lflat_comp
        movsd   .LONE(%rip), %xmm5
        jmp     .Lflat_m
.Lflat_comp:
        movsd   .LP75(%rip), %xmm7
        subsd   %xmm4, %xmm7
        divsd   .LHALF(%rip), %xmm7          # fz
        minsd   .LONE(%rip), %xmm7
        maxsd   %xmm7, %xmm5                 # f > fz ? f : fz
.Lflat_m:
        minsd   %xmm5, %xmm8                 # m < f ? m : f
        addq    $56, %r9
        decl    %ecx
        jnz     .Lflat
        movsd   %xmm8, 224(%rsp)

        # ---------------- reconstruct ----------------
        imulq   $56, %r12, %rax
        leaq    224(%r13,%rax), %r9          # pointer to cell c
        vmovsd  224(%rsp), %xmm15            # f
        vmovsd  .LONE(%rip), %xmm14
        vsubsd  %xmm15, %xmm14, %xmm14       # 1-f
        xorl    %eax, %eax
.Lrec:
        vmovsd  -112(%r9), %xmm0             # s0
        vmovsd  -56(%r9), %xmm1              # s1
        vmovsd  (%r9), %xmm2                 # s2
        vmovsd  56(%r9), %xmm3               # s3
        vmovsd  112(%r9), %xmm4              # s4

        # b1
        vmulsd  .LTWO(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5          # t
        vmulsd  .LFOUR(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .LTHREE(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6          # u
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  480(%rsp), %xmm5, %xmm5
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUART(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm8          # b1

        # b2
        vmulsd  .LTWO(%rip), %xmm2, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vsubsd  %xmm3, %xmm1, %xmm6
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  480(%rsp), %xmm5, %xmm5
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUART(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm9          # b2

        # b3
        vmulsd  .LTWO(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  .LTHREE(%rip), %xmm2, %xmm6
        vmulsd  .LFOUR(%rip), %xmm3, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  480(%rsp), %xmm5, %xmm5
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUART(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm10         # b3

        # tau and the 1 + tau/(b+eps) terms
        vsubsd  %xmm10, %xmm8, %xmm11
        vandpd  .LABS(%rip), %xmm11, %xmm11  # tau
        vaddsd  .LE36(%rip), %xmm8, %xmm5
        vdivsd  %xmm5, %xmm11, %xmm5
        vaddsd  .LONE(%rip), %xmm5, %xmm8
        vaddsd  .LE36(%rip), %xmm9, %xmm5
        vdivsd  %xmm5, %xmm11, %xmm5
        vaddsd  .LONE(%rip), %xmm5, %xmm9
        vaddsd  .LE36(%rip), %xmm10, %xmm5
        vdivsd  %xmm5, %xmm11, %xmm5
        vaddsd  .LONE(%rip), %xmm5, %xmm10

        # ---- up ----
        vmulsd  .LP1(%rip), %xmm8, %xmm5     # a1
        vmulsd  .LP6(%rip), %xmm9, %xmm6     # a2
        vmulsd  .LP3(%rip), %xmm10, %xmm7    # a3
        vaddsd  %xmm6, %xmm5, %xmm11
        vaddsd  %xmm7, %xmm11, %xmm11
        vmovsd  .LONE(%rip), %xmm12
        vdivsd  %xmm11, %xmm12, %xmm11       # inv
        vmulsd  %xmm5, %xmm11, %xmm5
        vmulsd  %xmm6, %xmm11, %xmm6
        vmulsd  %xmm7, %xmm11, %xmm7
        vmulsd  488(%rsp), %xmm0, %xmm12
        vmulsd  496(%rsp), %xmm1, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  504(%rsp), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm12, %xmm5, %xmm5
        vmulsd  512(%rsp), %xmm1, %xmm12
        vmulsd  520(%rsp), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  488(%rsp), %xmm3, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm12, %xmm6, %xmm6
        vmulsd  488(%rsp), %xmm2, %xmm12
        vmulsd  520(%rsp), %xmm3, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  512(%rsp), %xmm4, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm12, %xmm7, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm7, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vmulsd  %xmm14, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5          # up

        # ---- um ----
        vmulsd  .LP3(%rip), %xmm8, %xmm6     # a1
        vmulsd  .LP6(%rip), %xmm9, %xmm7     # a2
        vmulsd  .LP1(%rip), %xmm10, %xmm11   # a3
        vaddsd  %xmm7, %xmm6, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  .LONE(%rip), %xmm13
        vdivsd  %xmm12, %xmm13, %xmm12       # inv
        vmulsd  %xmm6, %xmm12, %xmm6
        vmulsd  %xmm7, %xmm12, %xmm7
        vmulsd  %xmm11, %xmm12, %xmm11
        vmulsd  512(%rsp), %xmm0, %xmm12
        vmulsd  520(%rsp), %xmm1, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  488(%rsp), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm12, %xmm6, %xmm6
        vmulsd  488(%rsp), %xmm1, %xmm12
        vmulsd  520(%rsp), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  512(%rsp), %xmm3, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm12, %xmm7, %xmm7
        vmulsd  504(%rsp), %xmm2, %xmm12
        vmulsd  496(%rsp), %xmm3, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  488(%rsp), %xmm4, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm11, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6
        vmulsd  %xmm14, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6          # um

        # monotonicity check
        vsubsd  %xmm2, %xmm5, %xmm7
        vsubsd  %xmm6, %xmm2, %xmm11
        vmulsd  %xmm11, %xmm7, %xmm7
        vxorpd  %xmm12, %xmm12, %xmm12
        vucomisd %xmm7, %xmm12
        jb      .Lrec_store                  # 0 < prod or NaN: keep
        vmovapd %xmm2, %xmm5
        vmovapd %xmm2, %xmm6
.Lrec_store:
        vmovsd  %xmm5, 160(%rsp,%rax,8)
        vmovsd  %xmm6, 96(%rsp,%rax,8)
        addq    $8, %r9
        incq    %rax
        cmpq    $7, %rax
        jne     .Lrec

        # floors
        vmovsd  8(%rsp), %xmm0
        vmaxsd  160(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 160(%rsp)
        vmaxsd  96(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 96(%rsp)
        vmovsd  16(%rsp), %xmm0
        vmaxsd  192(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 192(%rsp)
        vmaxsd  128(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 128(%rsp)

        testq   %r12, %r12
        js      .Lcopy

        # ---------------- riemann(prevp, qm) ----------------
        imulq   $40, %r12, %rdi
        addq    %rbx, %rdi                   # F
        xorl    %r8d, %r8d
        testq   %rbp, %rbp
        jz      .Lhflag_done
        movq    (%r15,%r12,8), %rax
        orq     8(%r15,%r12,8), %rax
        setnz   %r8b
.Lhflag_done:

        movsd   0(%rsp), %xmm15              # tiny
        xorpd   %xmm14, %xmm14
        movsd   32(%rsp), %xmm0              # rL
        ucomisd %xmm0, %xmm15
        jbe     .Lt1
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Lt1:   movsd   96(%rsp), %xmm0              # rR
        ucomisd %xmm0, %xmm15
        jbe     .Lt2
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Lt2:   movsd   64(%rsp), %xmm0              # pL
        ucomisd %xmm0, %xmm15
        jbe     .Lt3
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Lt3:   movsd   128(%rsp), %xmm0             # pR
        ucomisd %xmm0, %xmm15
        jbe     .Lt4
        ucomisd %xmm14, %xmm0
        ja      .Lzero
.Lt4:
        # conserved variables and fluxes of both sides
        leaq    32(%rsp), %r10
        leaq    232(%rsp), %r11
        movl    $2, %ecx
.Lside:
        vmovsd  0(%r10), %xmm0
        vmovsd  8(%r10), %xmm1
        vmovsd  16(%r10), %xmm2
        vmovsd  24(%r10), %xmm3
        vmovsd  32(%r10), %xmm4
        vmovsd  48(%r10), %xmm5
        vmovsd  %xmm0, 0(%r11)
        vmulsd  %xmm1, %xmm0, %xmm6
        vmovsd  %xmm6, 8(%r11)
        vmulsd  %xmm2, %xmm0, %xmm6
        vmovsd  %xmm6, 16(%r11)
        vmulsd  %xmm3, %xmm0, %xmm6
        vmovsd  %xmm6, 24(%r11)
        vmulsd  %xmm1, %xmm1, %xmm6
        vmulsd  %xmm2, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6          # u2
        vmulsd  .LHALF(%rip), %xmm0, %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7          # U4
        vmovsd  %xmm7, 32(%r11)
        vmulsd  %xmm1, %xmm0, %xmm6          # F0
        vmovsd  %xmm6, 80(%r11)
        vmulsd  %xmm1, %xmm6, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmovsd  %xmm8, 88(%r11)
        vmulsd  %xmm2, %xmm6, %xmm8
        vmovsd  %xmm8, 96(%r11)
        vmulsd  %xmm3, %xmm6, %xmm8
        vmovsd  %xmm8, 104(%r11)
        vaddsd  %xmm4, %xmm7, %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vmovsd  %xmm8, 112(%r11)
        leaq    96(%rsp), %r10
        leaq    272(%rsp), %r11
        decl    %ecx
        jnz     .Lside

        movsd   32(%rsp), %xmm0              # rL
        movsd   40(%rsp), %xmm1              # uL
        movsd   64(%rsp), %xmm2              # pL
        movsd   96(%rsp), %xmm3              # rR
        movsd   104(%rsp), %xmm4             # uR
        movsd   128(%rsp), %xmm5             # pR
        movsd   72(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm0, %xmm6
        sqrtsd  %xmm6, %xmm6                 # cL
        movsd   136(%rsp), %xmm7
        mulsd   %xmm5, %xmm7
        divsd   %xmm3, %xmm7
        sqrtsd  %xmm7, %xmm7                 # cR
        vsubsd  %xmm6, %xmm1, %xmm8
        vsubsd  %xmm7, %xmm4, %xmm9
        minsd   %xmm9, %xmm8                 # SL
        vaddsd  %xmm6, %xmm1, %xmm9
        vaddsd  %xmm7, %xmm4, %xmm10
        maxsd   %xmm10, %xmm9                # SR

        testl   %r8d, %r8d
        jz      .Lhllc

        # ---- HLL ----
        xorpd   %xmm10, %xmm10
        ucomisd %xmm10, %xmm8
        ja      .LcopyFL                     # SL > 0
        ucomisd %xmm9, %xmm10
        ja      .LcopyFR                     # SR < 0
        vsubsd  %xmm8, %xmm9, %xmm11         # SR-SL
        vmulsd  %xmm8, %xmm9, %xmm12         # SR*SL
        xorl    %eax, %eax
.Lhll_loop:
        movsd   312(%rsp,%rax,8), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   352(%rsp,%rax,8), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   272(%rsp,%rax,8), %xmm1
        subsd   232(%rsp,%rax,8), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm11, %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jne     .Lhll_loop
        jmp     .Lvisc

        # ---- HLLC ----
.Lhllc:
        xorpd   %xmm10, %xmm10
        ucomisd %xmm10, %xmm8
        jae     .LcopyFL                     # SL >= 0
        vsubsd  %xmm1, %xmm8, %xmm11         # nL
        vsubsd  %xmm4, %xmm9, %xmm12         # nR
        vmulsd  %xmm4, %xmm3, %xmm13
        vmulsd  %xmm12, %xmm13, %xmm13
        vmulsd  %xmm1, %xmm0, %xmm14
        vmulsd  %xmm11, %xmm14, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vaddsd  %xmm2, %xmm13, %xmm13
        vsubsd  %xmm5, %xmm13, %xmm13        # numerator
        vmulsd  %xmm12, %xmm3, %xmm14
        vmulsd  %xmm11, %xmm0, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14       # denominator
        vdivsd  %xmm14, %xmm13, %xmm13       # qs
        vmulsd  %xmm11, %xmm0, %xmm14
        vsubsd  %xmm1, %xmm13, %xmm15
        vmulsd  %xmm15, %xmm14, %xmm14
        vaddsd  %xmm2, %xmm14, %xmm14        # ps
        ucomisd %xmm10, %xmm13
        jae     .LstarL                      # qs >= 0
        ucomisd %xmm10, %xmm9
        jae     .LstarR                      # SR >= 0
        jmp     .LcopyFR
.LstarL:
        movapd  %xmm8, %xmm6                 # S
        movapd  %xmm11, %xmm7                # n
        movapd  %xmm2, %xmm15                # p
        movapd  %xmm1, %xmm12                # u
        leaq    232(%rsp), %r10
        jmp     .Lstar
.LstarR:
        movapd  %xmm9, %xmm6
        movapd  %xmm12, %xmm7
        movapd  %xmm5, %xmm15
        movapd  %xmm4, %xmm12
        leaq    272(%rsp), %r10
.Lstar:
        vsubsd  %xmm13, %xmm6, %xmm3         # d = S - qs
        movsd   0(%r10), %xmm0
        mulsd   %xmm7, %xmm0
        divsd   %xmm3, %xmm0                 # US0
        vmulsd  %xmm13, %xmm0, %xmm1         # US1
        movsd   16(%r10), %xmm2
        mulsd   %xmm7, %xmm2
        divsd   %xmm3, %xmm2                 # US2
        movsd   24(%r10), %xmm4
        mulsd   %xmm7, %xmm4
        divsd   %xmm3, %xmm4                 # US3
        movsd   32(%r10), %xmm5
        mulsd   %xmm7, %xmm5
        divsd   %xmm3, %xmm5
        vmulsd  %xmm13, %xmm14, %xmm8        # ps*qs
        vmulsd  %xmm12, %xmm15, %xmm9        # p*u
        subsd   %xmm9, %xmm8
        divsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm5                 # US4

        subsd   0(%r10), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   80(%r10), %xmm0
        movsd   %xmm0, 0(%rdi)
        subsd   8(%r10), %xmm1
        mulsd   %xmm6, %xmm1
        addsd   88(%r10), %xmm1
        movsd   %xmm1, 8(%rdi)
        subsd   16(%r10), %xmm2
        mulsd   %xmm6, %xmm2
        addsd   96(%r10), %xmm2
        movsd   %xmm2, 16(%rdi)
        subsd   24(%r10), %xmm4
        mulsd   %xmm6, %xmm4
        addsd   104(%r10), %xmm4
        movsd   %xmm4, 24(%rdi)
        subsd   32(%r10), %xmm5
        mulsd   %xmm6, %xmm5
        addsd   112(%r10), %xmm5
        movsd   %xmm5, 32(%rdi)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   %xmm0, 8(%rdi)
        movsd   %xmm0, 16(%rdi)
        movsd   %xmm0, 24(%rdi)
        movsd   %xmm0, 32(%rdi)
        jmp     .Lvisc

.LcopyFL:
        leaq    312(%rsp), %rsi
        jmp     .Lcopy5
.LcopyFR:
        leaq    352(%rsp), %rsi
.Lcopy5:
        movups  (%rsi), %xmm0
        movups  %xmm0, (%rdi)
        movups  16(%rsi), %xmm0
        movups  %xmm0, 16(%rdi)
        movsd   32(%rsi), %xmm0
        movsd   %xmm0, 32(%rdi)

        # ---------------- artificial viscosity ----------------
.Lvisc:
        imulq   $56, %r12, %rax
        leaq    168(%r13,%rax), %r10         # a = cell c-1
        leaq    224(%r13,%rax), %r11         # b = cell c
        movsd   8(%r11), %xmm0
        subsd   8(%r10), %xmm0
        xorpd   .LSIGN(%rip), %xmm0          # d
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   24(%rsp), %xmm0              # avisc

        movsd   8(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   0(%r10), %xmm2
        mulsd   .LHALF(%rip), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   48(%r10), %xmm1              # ea

        movsd   8(%r11), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%r11), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r11), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   0(%r11), %xmm4
        mulsd   .LHALF(%rip), %xmm4
        mulsd   %xmm4, %xmm3
        addsd   48(%r11), %xmm3              # eb

        subsd   %xmm3, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   32(%rdi), %xmm1
        movsd   %xmm1, 32(%rdi)

        movsd   0(%r10), %xmm1
        subsd   0(%r11), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0(%rdi), %xmm1
        movsd   %xmm1, 0(%rdi)

        movsd   0(%r10), %xmm1
        mulsd   8(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   8(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   8(%rdi), %xmm1
        movsd   %xmm1, 8(%rdi)

        movsd   0(%r10), %xmm1
        mulsd   16(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   16(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   16(%rdi), %xmm1
        movsd   %xmm1, 16(%rdi)

        movsd   0(%r10), %xmm1
        mulsd   24(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   24(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   24(%rdi), %xmm1
        movsd   %xmm1, 24(%rdi)

        # ---------------- prevp = qp ----------------
.Lcopy:
        movups  160(%rsp), %xmm0
        movups  %xmm0, 32(%rsp)
        movups  176(%rsp), %xmm0
        movups  %xmm0, 48(%rsp)
        movups  192(%rsp), %xmm0
        movups  %xmm0, 64(%rsp)
        movsd   208(%rsp), %xmm0
        movsd   %xmm0, 80(%rsp)

        incq    %r12
        cmpq    %r14, %r12
        jle     .Lcell

        addq    $616, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size spark_faceflux, .-spark_faceflux

        .section .note.GNU-stack,"",@progbits
