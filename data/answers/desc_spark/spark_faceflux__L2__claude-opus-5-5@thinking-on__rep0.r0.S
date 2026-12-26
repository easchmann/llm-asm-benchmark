# spark_faceflux: x-direction face fluxes (flattened WENO5 + HLLC/HLL + art. viscosity)
# GNU as, AT&T syntax, x86-64 SysV.
#
# Stack frame layout (offsets from %rsp):
#   0   VL[7]        56  VR[7]
#   112 tiny  120 smalldens  128 smallpres  136 cvisc
#   144 fC    152 1-fC
#   160 FL[5] 200 FR[5] 240 UL[5] 280 UR[5] 320 OUT[5]
#   360 SL 368 SR 376 qstar 384 pstar 392 EL 400 ER 408 cL 416 cR
#   424 USTAR[5]  464 (0.85-0.75)

        .section .rodata
        .align 16
ABSMASK: .quad 0x7fffffffffffffff, 0
ONE:    .double 1.0
HALF:   .double 0.5
C085:   .double 0.85
C075:   .double 0.75
C025:   .double 0.25
ETA:    .double 1e-99
EPS36:  .double 1e-36
C4:     .double 4.0
C3:     .double 3.0
C1312:  .quad 0x3FF1555555555555
C13:    .quad 0x3FD5555555555555
C76:    .quad 0x3FF2AAAAAAAAAAAB
C116:   .quad 0x3FFD555555555555
C16:    .quad 0x3FC5555555555555
C56:    .quad 0x3FEAAAAAAAAAAAAB
G01:    .double 0.1
G03:    .double 0.3
G06:    .double 0.6

        .text

.macro TCHK off
        movsd   \off(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     3f
        ucomisd %xmm0, %xmm6
        ja      .Lzero
3:
.endm

.macro STATE b, fo, uo, eo, co
        movsd   \b+40(%rsp), %xmm0
        mulsd   \b+32(%rsp), %xmm0
        divsd   \b(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, \co(%rsp)
        movsd   \b+8(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   \b+16(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   \b+24(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   HALF(%rip), %xmm2
        mulsd   \b(%rsp), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   \b+48(%rsp), %xmm1
        movsd   %xmm1, \eo(%rsp)
        movsd   %xmm1, \uo+32(%rsp)
        movsd   \b(%rsp), %xmm3
        movsd   %xmm3, \uo(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   \b+8(%rsp), %xmm4
        movsd   %xmm4, \uo+8(%rsp)
        movsd   %xmm4, \fo(%rsp)
        movapd  %xmm3, %xmm5
        mulsd   \b+16(%rsp), %xmm5
        movsd   %xmm5, \uo+16(%rsp)
        movapd  %xmm3, %xmm5
        mulsd   \b+24(%rsp), %xmm5
        movsd   %xmm5, \uo+24(%rsp)
        movapd  %xmm4, %xmm5
        mulsd   \b+8(%rsp), %xmm5
        addsd   \b+32(%rsp), %xmm5
        movsd   %xmm5, \fo+8(%rsp)
        movapd  %xmm4, %xmm5
        mulsd   \b+16(%rsp), %xmm5
        movsd   %xmm5, \fo+16(%rsp)
        movapd  %xmm4, %xmm5
        mulsd   \b+24(%rsp), %xmm5
        movsd   %xmm5, \fo+24(%rsp)
        movapd  %xmm1, %xmm5
        addsd   \b+32(%rsp), %xmm5
        mulsd   \b+8(%rsp), %xmm5
        movsd   %xmm5, \fo+32(%rsp)
.endm

        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $472, %rsp
        mov     %rdi, %r12
        mov     %rsi, %r13
        mov     %rdx, %r14
        mov     %rcx, %r15
        mov     %r8, %rbx
        movsd   %xmm0, 112(%rsp)
        movsd   %xmm1, 120(%rsp)
        movsd   %xmm2, 128(%rsp)
        movsd   %xmm3, 136(%rsp)
        movsd   C085(%rip), %xmm0
        subsd   C075(%rip), %xmm0
        movsd   %xmm0, 464(%rsp)
        xor     %ebp, %ebp

.Lface:
        imul    $56, %rbp, %r8
        lea     168(%r13,%r8), %r8          # pointer to cell A = f-1
        xor     %esi, %esi
        mov     %r8, %r10
.Lside:
        # ---- flattening coefficient f_C ----
        lea     -56(%r10), %r11
        movsd   ONE(%rip), %xmm15
        mov     $3, %ecx
.Lflat:
        movsd   88(%r11), %xmm0
        subsd   -24(%r11), %xmm0
        andpd   ABSMASK(%rip), %xmm0        # dp
        movsd   144(%r11), %xmm1
        subsd   -80(%r11), %xmm1
        andpd   ABSMASK(%rip), %xmm1
        maxsd   ETA(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                # b
        movsd   C085(%rip), %xmm4
        subsd   %xmm2, %xmm4
        divsd   464(%rsp), %xmm4
        minsd   ONE(%rip), %xmm4
        xorpd   %xmm3, %xmm3
        maxsd   %xmm3, %xmm4                # a
        movsd   ONE(%rip), %xmm5
        movsd   -48(%r11), %xmm6
        ucomisd 64(%r11), %xmm6
        jbe     2f
        movsd   40(%r11), %xmm7
        mulsd   32(%r11), %xmm7
        divsd   %xmm7, %xmm0                # Z
        movsd   C075(%rip), %xmm5
        subsd   %xmm0, %xmm5
        divsd   HALF(%rip), %xmm5
        minsd   ONE(%rip), %xmm5
        maxsd   %xmm4, %xmm5
2:
        minsd   %xmm5, %xmm15
        add     $56, %r11
        dec     %ecx
        jnz     .Lflat
        movsd   %xmm15, 144(%rsp)
        movsd   ONE(%rip), %xmm0
        subsd   %xmm15, %xmm0
        movsd   %xmm0, 152(%rsp)

        # ---- reconstruction of the 7 variables ----
        mov     %r10, %r9
        xor     %ecx, %ecx
.Lvar:
        movsd   -112(%r9), %xmm0            # qm2
        movsd   -56(%r9), %xmm1             # qm1
        movsd   (%r9), %xmm2                # q0
        movsd   56(%r9), %xmm3              # q1
        movsd   112(%r9), %xmm4             # q2
        # beta1
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6
        movapd  %xmm0, %xmm5
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   C1312(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulsd   C4(%rip), %xmm6
        movapd  %xmm0, %xmm7
        subsd   %xmm6, %xmm7
        movapd  %xmm2, %xmm6
        mulsd   C3(%rip), %xmm6
        addsd   %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   C025(%rip), %xmm7
        addsd   %xmm7, %xmm5
        movapd  %xmm5, %xmm10
        # beta2
        movapd  %xmm2, %xmm6
        addsd   %xmm6, %xmm6
        movapd  %xmm1, %xmm5
        subsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   C1312(%rip), %xmm5
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   C025(%rip), %xmm7
        addsd   %xmm7, %xmm5
        movapd  %xmm5, %xmm11
        # beta3
        movapd  %xmm3, %xmm6
        addsd   %xmm6, %xmm6
        movapd  %xmm2, %xmm5
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   C1312(%rip), %xmm5
        movapd  %xmm2, %xmm7
        mulsd   C3(%rip), %xmm7
        movapd  %xmm3, %xmm6
        mulsd   C4(%rip), %xmm6
        subsd   %xmm6, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   C025(%rip), %xmm7
        addsd   %xmm7, %xmm5
        movapd  %xmm5, %xmm12
        # tau5
        movapd  %xmm10, %xmm13
        subsd   %xmm12, %xmm13
        andpd   ABSMASK(%rip), %xmm13
        # r_k = 1 + tau5/(beta_k+1e-36)
        addsd   EPS36(%rip), %xmm10
        movapd  %xmm13, %xmm5
        divsd   %xmm10, %xmm5
        addsd   ONE(%rip), %xmm5
        movapd  %xmm5, %xmm10
        addsd   EPS36(%rip), %xmm11
        movapd  %xmm13, %xmm5
        divsd   %xmm11, %xmm5
        addsd   ONE(%rip), %xmm5
        movapd  %xmm5, %xmm11
        addsd   EPS36(%rip), %xmm12
        movapd  %xmm13, %xmm5
        divsd   %xmm12, %xmm5
        addsd   ONE(%rip), %xmm5
        movapd  %xmm5, %xmm12
        # ---- plus weights ----
        movsd   G01(%rip), %xmm5
        mulsd   %xmm10, %xmm5
        movsd   G06(%rip), %xmm6
        mulsd   %xmm11, %xmm6
        movsd   G03(%rip), %xmm7
        mulsd   %xmm12, %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        # P1
        movapd  %xmm0, %xmm9
        mulsd   C13(%rip), %xmm9
        movapd  %xmm1, %xmm13
        mulsd   C76(%rip), %xmm13
        subsd   %xmm13, %xmm9
        movapd  %xmm2, %xmm13
        mulsd   C116(%rip), %xmm13
        addsd   %xmm13, %xmm9
        mulsd   %xmm5, %xmm9
        movapd  %xmm9, %xmm14
        # P2
        movapd  %xmm2, %xmm9
        mulsd   C56(%rip), %xmm9
        movapd  %xmm1, %xmm13
        mulsd   C16(%rip), %xmm13
        subsd   %xmm13, %xmm9
        movapd  %xmm3, %xmm13
        mulsd   C13(%rip), %xmm13
        addsd   %xmm13, %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm14
        # P3
        movapd  %xmm2, %xmm9
        mulsd   C13(%rip), %xmm9
        movapd  %xmm3, %xmm13
        mulsd   C56(%rip), %xmm13
        addsd   %xmm13, %xmm9
        movapd  %xmm4, %xmm13
        mulsd   C16(%rip), %xmm13
        subsd   %xmm13, %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm14
        mulsd   144(%rsp), %xmm14
        movapd  %xmm2, %xmm13
        mulsd   152(%rsp), %xmm13
        addsd   %xmm13, %xmm14              # q+
        # ---- minus weights ----
        movsd   G03(%rip), %xmm5
        mulsd   %xmm10, %xmm5
        movsd   G06(%rip), %xmm6
        mulsd   %xmm11, %xmm6
        movsd   G01(%rip), %xmm7
        mulsd   %xmm12, %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        # M1
        movapd  %xmm1, %xmm9
        mulsd   C56(%rip), %xmm9
        movapd  %xmm0, %xmm13
        mulsd   C16(%rip), %xmm13
        subsd   %xmm13, %xmm9
        movapd  %xmm2, %xmm13
        mulsd   C13(%rip), %xmm13
        addsd   %xmm13, %xmm9
        mulsd   %xmm5, %xmm9
        movapd  %xmm9, %xmm15
        # M2
        movapd  %xmm1, %xmm9
        mulsd   C13(%rip), %xmm9
        movapd  %xmm2, %xmm13
        mulsd   C56(%rip), %xmm13
        addsd   %xmm13, %xmm9
        movapd  %xmm3, %xmm13
        mulsd   C16(%rip), %xmm13
        subsd   %xmm13, %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm15
        # M3
        movapd  %xmm2, %xmm9
        mulsd   C116(%rip), %xmm9
        movapd  %xmm3, %xmm13
        mulsd   C76(%rip), %xmm13
        subsd   %xmm13, %xmm9
        movapd  %xmm4, %xmm13
        mulsd   C13(%rip), %xmm13
        addsd   %xmm13, %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm15
        mulsd   144(%rsp), %xmm15
        movapd  %xmm2, %xmm13
        mulsd   152(%rsp), %xmm13
        addsd   %xmm13, %xmm15              # q-
        # monotonicity check
        movapd  %xmm14, %xmm5
        subsd   %xmm2, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm15, %xmm6
        mulsd   %xmm6, %xmm5
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm5
        ja      1f
        movapd  %xmm2, %xmm14
        movapd  %xmm2, %xmm15
1:
        test    %esi, %esi
        jnz     5f
        movsd   %xmm14, (%rsp,%rcx,8)
        jmp     6f
5:
        movsd   %xmm15, 56(%rsp,%rcx,8)
6:
        add     $8, %r9
        inc     %ecx
        cmp     $7, %ecx
        jb      .Lvar

        test    %esi, %esi
        jnz     .Lsidesdone
        mov     $1, %esi
        lea     56(%r8), %r10
        jmp     .Lside

.Lsidesdone:
        # ---- clamp ----
        movsd   (%rsp), %xmm0
        maxsd   120(%rsp), %xmm0
        movsd   %xmm0, (%rsp)
        movsd   56(%rsp), %xmm0
        maxsd   120(%rsp), %xmm0
        movsd   %xmm0, 56(%rsp)
        movsd   32(%rsp), %xmm0
        maxsd   128(%rsp), %xmm0
        movsd   %xmm0, 32(%rsp)
        movsd   88(%rsp), %xmm0
        maxsd   128(%rsp), %xmm0
        movsd   %xmm0, 88(%rsp)
        # ---- tiny check ----
        xorpd   %xmm7, %xmm7
        movsd   112(%rsp), %xmm6
        TCHK    0
        TCHK    32
        TCHK    56
        TCHK    88
        # ---- states ----
        STATE   0, 160, 240, 392, 408
        STATE   56, 200, 280, 400, 416
        movsd   8(%rsp), %xmm0
        subsd   408(%rsp), %xmm0
        movsd   64(%rsp), %xmm1
        subsd   416(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 360(%rsp)
        movsd   8(%rsp), %xmm0
        addsd   408(%rsp), %xmm0
        movsd   64(%rsp), %xmm1
        addsd   416(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 368(%rsp)

        test    %r15, %r15
        jz      .Lhllc
        mov     (%r14,%rbp,8), %rax
        or      8(%r14,%rbp,8), %rax
        jz      .Lhllc

        # ---- HLL ----
        movsd   360(%rsp), %xmm0
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm0
        ja      .LcopyFL
        movsd   368(%rsp), %xmm1
        ucomisd %xmm1, %xmm7
        ja      .LcopyFR
        movapd  %xmm1, %xmm2
        subsd   %xmm0, %xmm2                # SR-SL
        movapd  %xmm1, %xmm3
        mulsd   %xmm0, %xmm3                # SR*SL
        xor     %ecx, %ecx
.Lhllloop:
        movsd   160(%rsp,%rcx,8), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   200(%rsp,%rcx,8), %xmm5
        mulsd   %xmm0, %xmm5
        subsd   %xmm5, %xmm4
        movsd   280(%rsp,%rcx,8), %xmm5
        subsd   240(%rsp,%rcx,8), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, 320(%rsp,%rcx,8)
        inc     %ecx
        cmp     $5, %ecx
        jb      .Lhllloop
        jmp     .Lvisc

        # ---- HLLC ----
.Lhllc:
        movsd   360(%rsp), %xmm0
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm0
        jae     .LcopyFL
        movsd   368(%rsp), %xmm1
        subsd   64(%rsp), %xmm1             # SR-uR
        movsd   360(%rsp), %xmm2
        subsd   8(%rsp), %xmm2              # SL-uL
        movsd   56(%rsp), %xmm3
        mulsd   64(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   (%rsp), %xmm4
        mulsd   8(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        subsd   %xmm4, %xmm3
        addsd   32(%rsp), %xmm3
        subsd   88(%rsp), %xmm3
        movsd   56(%rsp), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   (%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm5, %xmm3
        movsd   %xmm3, 376(%rsp)            # q*
        movsd   (%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        movapd  %xmm3, %xmm6
        subsd   8(%rsp), %xmm6
        mulsd   %xmm6, %xmm4
        addsd   32(%rsp), %xmm4
        movsd   %xmm4, 384(%rsp)            # p*
        ucomisd %xmm7, %xmm3
        jae     .LstarL
        movsd   368(%rsp), %xmm1
        ucomisd %xmm7, %xmm1
        jae     .LstarR
        jmp     .LcopyFR

.LstarL:
        lea     (%rsp), %r9
        lea     160(%rsp), %r10
        lea     240(%rsp), %r11
        movsd   360(%rsp), %xmm8
        movsd   392(%rsp), %xmm9
        jmp     .Lstar
.LstarR:
        lea     56(%rsp), %r9
        lea     200(%rsp), %r10
        lea     280(%rsp), %r11
        movsd   368(%rsp), %xmm8
        movsd   400(%rsp), %xmm9
.Lstar:
        movapd  %xmm8, %xmm0
        subsd   8(%r9), %xmm0               # N
        movapd  %xmm8, %xmm1
        subsd   376(%rsp), %xmm1            # D
        movsd   (%r9), %xmm2
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, 424(%rsp)
        movapd  %xmm2, %xmm3
        mulsd   376(%rsp), %xmm3
        movsd   %xmm3, 432(%rsp)
        movsd   (%r9), %xmm3
        mulsd   16(%r9), %xmm3
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        movsd   %xmm3, 440(%rsp)
        movsd   (%r9), %xmm3
        mulsd   24(%r9), %xmm3
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        movsd   %xmm3, 448(%rsp)
        movapd  %xmm9, %xmm3
        mulsd   %xmm0, %xmm3
        movsd   384(%rsp), %xmm4
        mulsd   376(%rsp), %xmm4
        addsd   %xmm4, %xmm3
        movsd   32(%r9), %xmm4
        mulsd   8(%r9), %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm1, %xmm3
        movsd   %xmm3, 456(%rsp)
        xor     %ecx, %ecx
.Lstarloop:
        movsd   424(%rsp,%rcx,8), %xmm4
        subsd   (%r11,%rcx,8), %xmm4
        mulsd   %xmm8, %xmm4
        addsd   (%r10,%rcx,8), %xmm4
        movsd   %xmm4, 320(%rsp,%rcx,8)
        inc     %ecx
        cmp     $5, %ecx
        jb      .Lstarloop
        jmp     .Lvisc

.LcopyFL:
        xor     %ecx, %ecx
.LcflLoop:
        movsd   160(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, 320(%rsp,%rcx,8)
        inc     %ecx
        cmp     $5, %ecx
        jb      .LcflLoop
        jmp     .Lvisc

.LcopyFR:
        xor     %ecx, %ecx
.LcfrLoop:
        movsd   200(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, 320(%rsp,%rcx,8)
        inc     %ecx
        cmp     $5, %ecx
        jb      .LcfrLoop
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 320(%rsp)
        movsd   %xmm0, 328(%rsp)
        movsd   %xmm0, 336(%rsp)
        movsd   %xmm0, 344(%rsp)
        movsd   %xmm0, 352(%rsp)

        # ---- artificial viscosity and store ----
.Lvisc:
        movsd   8(%r8), %xmm0
        subsd   64(%r8), %xmm0
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm0
        mulsd   136(%rsp), %xmm0            # nu
        lea     (%rbp,%rbp,4), %rdx
        lea     (%rbx,%rdx,8), %rdx
        # mass
        movsd   (%r8), %xmm1
        subsd   56(%r8), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   320(%rsp), %xmm1
        movsd   %xmm1, (%rdx)
        # x-momentum
        movsd   (%r8), %xmm1
        mulsd   8(%r8), %xmm1
        movsd   56(%r8), %xmm2
        mulsd   64(%r8), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   328(%rsp), %xmm1
        movsd   %xmm1, 8(%rdx)
        # y-momentum
        movsd   (%r8), %xmm1
        mulsd   16(%r8), %xmm1
        movsd   56(%r8), %xmm2
        mulsd   72(%r8), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   336(%rsp), %xmm1
        movsd   %xmm1, 16(%rdx)
        # z-momentum
        movsd   (%r8), %xmm1
        mulsd   24(%r8), %xmm1
        movsd   56(%r8), %xmm2
        mulsd   80(%r8), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   344(%rsp), %xmm1
        movsd   %xmm1, 24(%rdx)
        # energy: EvA
        movsd   8(%r8), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r8), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r8), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   HALF(%rip), %xmm2
        mulsd   (%r8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   48(%r8), %xmm1
        # EvB
        movsd   64(%r8), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   72(%r8), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        movsd   80(%r8), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        movsd   HALF(%rip), %xmm2
        mulsd   56(%r8), %xmm2
        mulsd   %xmm2, %xmm3
        addsd   104(%r8), %xmm3
        subsd   %xmm3, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   352(%rsp), %xmm1
        movsd   %xmm1, 32(%rdx)

        inc     %rbp
        cmp     %r12, %rbp
        jle     .Lface

        add     $472, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .note.GNU-stack,"",@progbits
