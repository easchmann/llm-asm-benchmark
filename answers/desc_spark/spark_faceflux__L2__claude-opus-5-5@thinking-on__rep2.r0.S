# spark_faceflux: x86-64 SysV, GNU as, AT&T syntax
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)

        .section .rodata
        .align 16
.LABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LONE:  .double 1.0
.LHALF: .double 0.5
.LC085: .double 0.85
.LC075: .double 0.75
.LETA:  .double 1e-99
.LEPS:  .double 1e-36
.LFOUR: .double 4.0
.LTHREE:.double 3.0
.LQUART:.double 0.25
.LC1312:.quad 0x3FF1555555555555
.LC13:  .quad 0x3FD5555555555555
.LC16:  .quad 0x3FC5555555555555
.LNC16: .quad 0xBFC5555555555555
.LC56:  .quad 0x3FEAAAAAAAAAAAAB
.LC76:  .quad 0x3FF2AAAAAAAAAAAB
.LC116: .quad 0x3FFD555555555555
.LG01:  .double 0.1
.LG06:  .double 0.6
.LG03:  .double 0.3

        .text

# stack layout (from rsp):
#   0   : cell k=0 recon: plus[7] at 0, minus[7] at 56   -> VL = 0
#   112 : cell k=1 recon: plus[7] at 112, minus[7] at 168 -> VR = 168
#   224 : side L: U[5] 224..256, F[5] 264..296, c 304
#   320 : side R: U[5] 320..352, F[5] 360..392, c 400
#   416 : Riemann flux result [5]
#   456 tiny, 464 smalldens, 472 smallpres, 480 cvisc
#   488 flattening f, 496 (1-f), 504 (0.85-0.75)

.macro CHK off
        movsd   \off(%rsp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lck\@
        ucomisd %xmm7, %xmm0
        jb      .Lzero
.Lck\@:
.endm

.macro SIDE v, o
        movsd   \v(%rsp), %xmm0
        movsd   \v+8(%rsp), %xmm1
        movsd   \v+16(%rsp), %xmm2
        movsd   \v+24(%rsp), %xmm3
        movsd   \v+32(%rsp), %xmm4
        movsd   %xmm0, \o(%rsp)
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, \o+8(%rsp)
        movsd   %xmm5, \o+40(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, \o+16(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \o+24(%rsp)
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .LHALF(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   \v+48(%rsp), %xmm7
        movsd   %xmm7, \o+32(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm4, %xmm6
        movsd   %xmm6, \o+48(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, \o+56(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \o+64(%rsp)
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, \o+72(%rsp)
        movsd   \v+40(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        divsd   %xmm0, %xmm6
        sqrtsd  %xmm6, %xmm6
        movsd   %xmm6, \o+80(%rsp)
.endm

# S in xmm14, N in xmm15, q* in xmm12, p* in xmm13
.macro STAR v, o
        movapd  %xmm14, %xmm5
        subsd   %xmm12, %xmm5
        movsd   \v(%rsp), %xmm0
        mulsd   %xmm15, %xmm0
        divsd   %xmm5, %xmm0
        movapd  %xmm0, %xmm1
        mulsd   %xmm12, %xmm1
        movsd   \o+16(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        divsd   %xmm5, %xmm2
        movsd   \o+24(%rsp), %xmm3
        mulsd   %xmm15, %xmm3
        divsd   %xmm5, %xmm3
        movsd   \o+32(%rsp), %xmm4
        mulsd   %xmm15, %xmm4
        movapd  %xmm13, %xmm7
        mulsd   %xmm12, %xmm7
        addsd   %xmm7, %xmm4
        movsd   \v+32(%rsp), %xmm7
        mulsd   \v+8(%rsp), %xmm7
        subsd   %xmm7, %xmm4
        divsd   %xmm5, %xmm4
        subsd   \o(%rsp), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   \o+40(%rsp), %xmm0
        movsd   %xmm0, 416(%rsp)
        subsd   \o+8(%rsp), %xmm1
        mulsd   %xmm14, %xmm1
        addsd   \o+48(%rsp), %xmm1
        movsd   %xmm1, 424(%rsp)
        subsd   \o+16(%rsp), %xmm2
        mulsd   %xmm14, %xmm2
        addsd   \o+56(%rsp), %xmm2
        movsd   %xmm2, 432(%rsp)
        subsd   \o+24(%rsp), %xmm3
        mulsd   %xmm14, %xmm3
        addsd   \o+64(%rsp), %xmm3
        movsd   %xmm3, 440(%rsp)
        subsd   \o+32(%rsp), %xmm4
        mulsd   %xmm14, %xmm4
        addsd   \o+72(%rsp), %xmm4
        movsd   %xmm4, 448(%rsp)
.endm

        .globl spark_faceflux
        .type spark_faceflux, @function
spark_faceflux:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $536, %rsp
        movsd   %xmm0, 456(%rsp)
        movsd   %xmm1, 464(%rsp)
        movsd   %xmm2, 472(%rsp)
        movsd   %xmm3, 480(%rsp)
        movsd   .LC085(%rip), %xmm0
        subsd   .LC075(%rip), %xmm0
        movsd   %xmm0, 504(%rsp)
        mov     %rdi, %r13
        mov     %rsi, %r14
        mov     %rdx, %r15
        mov     %rcx, %rbp
        mov     %r8, %rbx
        xor     %r12d, %r12d

.Lface:
        xor     %r9d, %r9d
.Lcell:
        lea     3(%r12,%r9), %rax
        imul    $56, %rax, %rax
        lea     (%r14,%rax), %r10          # cell C base

        # ---- flattening ----
        movsd   .LONE(%rip), %xmm15
        lea     -56(%r10), %r11
        mov     $3, %ecx
.Lflat:
        movsd   88(%r11), %xmm0
        subsd   -24(%r11), %xmm0
        andpd   .LABS(%rip), %xmm0          # dp
        movsd   144(%r11), %xmm1
        subsd   -80(%r11), %xmm1
        andpd   .LABS(%rip), %xmm1
        movsd   .LETA(%rip), %xmm2
        maxsd   %xmm1, %xmm2
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3                # b
        movsd   40(%r11), %xmm4
        mulsd   32(%r11), %xmm4
        movapd  %xmm0, %xmm5
        divsd   %xmm4, %xmm5                # Z
        movsd   .LC085(%rip), %xmm6
        subsd   %xmm3, %xmm6
        divsd   504(%rsp), %xmm6
        minsd   .LONE(%rip), %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm6                # a
        movsd   .LONE(%rip), %xmm8
        movsd   -48(%r11), %xmm9            # u[j-1]
        ucomisd 64(%r11), %xmm9             # u[j-1] > u[j+1] ?
        jbe     1f
        movsd   .LC075(%rip), %xmm8
        subsd   %xmm5, %xmm8
        divsd   .LHALF(%rip), %xmm8
        minsd   .LONE(%rip), %xmm8
        maxsd   %xmm6, %xmm8
1:
        minsd   %xmm8, %xmm15
        add     $56, %r11
        dec     %ecx
        jnz     .Lflat
        movsd   %xmm15, 488(%rsp)
        movsd   .LONE(%rip), %xmm0
        subsd   %xmm15, %xmm0
        movsd   %xmm0, 496(%rsp)

        # ---- reconstruction ----
        imul    $112, %r9, %rax
        add     %rsp, %rax
        mov     %r10, %r11
        mov     $7, %ecx
.Lrec:
        movsd   -112(%r11), %xmm0
        movsd   -56(%r11), %xmm1
        movsd   (%r11), %xmm2
        movsd   56(%r11), %xmm3
        movsd   112(%r11), %xmm4
        # beta1
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC1312(%rip), %xmm6
        movsd   .LFOUR(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm0, %xmm8
        subsd   %xmm7, %xmm8
        movsd   .LTHREE(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LQUART(%rip), %xmm8
        movapd  %xmm6, %xmm10
        addsd   %xmm8, %xmm10
        # beta2
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC1312(%rip), %xmm6
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LQUART(%rip), %xmm7
        movapd  %xmm6, %xmm11
        addsd   %xmm7, %xmm11
        # beta3
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC1312(%rip), %xmm6
        movsd   .LTHREE(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .LFOUR(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LQUART(%rip), %xmm7
        movapd  %xmm6, %xmm12
        addsd   %xmm7, %xmm12
        # tau5
        movapd  %xmm10, %xmm13
        subsd   %xmm12, %xmm13
        andpd   .LABS(%rip), %xmm13
        # r_k = 1 + tau/(beta_k+eps)
        addsd   .LEPS(%rip), %xmm10
        movapd  %xmm13, %xmm6
        divsd   %xmm10, %xmm6
        movsd   .LONE(%rip), %xmm10
        addsd   %xmm6, %xmm10
        addsd   .LEPS(%rip), %xmm11
        movapd  %xmm13, %xmm6
        divsd   %xmm11, %xmm6
        movsd   .LONE(%rip), %xmm11
        addsd   %xmm6, %xmm11
        addsd   .LEPS(%rip), %xmm12
        movapd  %xmm13, %xmm6
        divsd   %xmm12, %xmm6
        movsd   .LONE(%rip), %xmm12
        addsd   %xmm6, %xmm12
        # P1
        movsd   .LC13(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   .LC76(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   .LC116(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        # P2
        movsd   .LNC16(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   .LC56(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .LC13(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        # P3
        movsd   .LC13(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .LC56(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .LC16(%rip), %xmm8
        mulsd   %xmm4, %xmm8
        subsd   %xmm8, %xmm7
        # plus weights
        movsd   .LG01(%rip), %xmm8
        mulsd   %xmm10, %xmm8
        movsd   .LG06(%rip), %xmm9
        mulsd   %xmm11, %xmm9
        movsd   .LG03(%rip), %xmm13
        mulsd   %xmm12, %xmm13
        movapd  %xmm8, %xmm14
        addsd   %xmm9, %xmm14
        addsd   %xmm13, %xmm14
        divsd   %xmm14, %xmm8
        divsd   %xmm14, %xmm9
        divsd   %xmm14, %xmm13
        mulsd   %xmm8, %xmm5
        mulsd   %xmm9, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm13, %xmm7
        addsd   %xmm7, %xmm5
        mulsd   488(%rsp), %xmm5
        movsd   496(%rsp), %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm5, %xmm14               # qp
        # M1
        movsd   .LNC16(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   .LC56(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm6, %xmm5
        movsd   .LC13(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        # M2
        movsd   .LC13(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   .LC56(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .LC16(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        subsd   %xmm7, %xmm6
        # M3
        movsd   .LC116(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .LC76(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm7
        movsd   .LC13(%rip), %xmm8
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm7
        # minus weights
        movsd   .LG03(%rip), %xmm8
        mulsd   %xmm10, %xmm8
        movsd   .LG06(%rip), %xmm9
        mulsd   %xmm11, %xmm9
        movsd   .LG01(%rip), %xmm13
        mulsd   %xmm12, %xmm13
        movapd  %xmm8, %xmm15
        addsd   %xmm9, %xmm15
        addsd   %xmm13, %xmm15
        divsd   %xmm15, %xmm8
        divsd   %xmm15, %xmm9
        divsd   %xmm15, %xmm13
        mulsd   %xmm8, %xmm5
        mulsd   %xmm9, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm13, %xmm7
        addsd   %xmm7, %xmm5
        mulsd   488(%rsp), %xmm5
        movsd   496(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5                # qm
        # monotonicity check
        movapd  %xmm14, %xmm6
        subsd   %xmm2, %xmm6
        movapd  %xmm2, %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm6
        xorpd   %xmm8, %xmm8
        ucomisd %xmm6, %xmm8
        jb      2f
        movapd  %xmm2, %xmm14
        movapd  %xmm2, %xmm5
2:
        movsd   %xmm14, (%rax)
        movsd   %xmm5, 56(%rax)
        add     $8, %rax
        add     $8, %r11
        dec     %ecx
        jnz     .Lrec

        inc     %r9
        cmp     $2, %r9
        jb      .Lcell

        # ---- face states: floors ----
        movsd   464(%rsp), %xmm1
        maxsd   0(%rsp), %xmm1
        movsd   %xmm1, 0(%rsp)
        movsd   472(%rsp), %xmm1
        maxsd   32(%rsp), %xmm1
        movsd   %xmm1, 32(%rsp)
        movsd   464(%rsp), %xmm1
        maxsd   168(%rsp), %xmm1
        movsd   %xmm1, 168(%rsp)
        movsd   472(%rsp), %xmm1
        maxsd   200(%rsp), %xmm1
        movsd   %xmm1, 200(%rsp)

        # ---- tiny check ----
        xorpd   %xmm6, %xmm6
        movsd   456(%rsp), %xmm7
        CHK 0
        CHK 32
        CHK 168
        CHK 200

        SIDE 0, 224
        SIDE 168, 320

        xorpd   %xmm6, %xmm6
        movsd   8(%rsp), %xmm8
        subsd   304(%rsp), %xmm8
        movsd   176(%rsp), %xmm1
        subsd   400(%rsp), %xmm1
        minsd   %xmm1, %xmm8                # SL
        movsd   8(%rsp), %xmm9
        addsd   304(%rsp), %xmm9
        movsd   176(%rsp), %xmm1
        addsd   400(%rsp), %xmm1
        maxsd   %xmm1, %xmm9                # SR

        test    %rbp, %rbp
        jz      .Lhllc
        cmpq    $0, (%r15,%r12,8)
        jne     .Lhll
        cmpq    $0, 8(%r15,%r12,8)
        je      .Lhllc
.Lhll:
        ucomisd %xmm6, %xmm8
        ja      .LuseFL
        ucomisd %xmm9, %xmm6
        ja      .LuseFR
        movapd  %xmm9, %xmm10
        subsd   %xmm8, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm8, %xmm11
        xor     %eax, %eax
.Lhllloop:
        movsd   264(%rsp,%rax), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   360(%rsp,%rax), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   320(%rsp,%rax), %xmm1
        subsd   224(%rsp,%rax), %xmm1
        mulsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, 416(%rsp,%rax)
        add     $8, %rax
        cmp     $40, %rax
        jb      .Lhllloop
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm6, %xmm8
        jae     .LuseFL
        movapd  %xmm8, %xmm10
        subsd   8(%rsp), %xmm10             # NL
        movapd  %xmm9, %xmm11
        subsd   176(%rsp), %xmm11           # NR
        movsd   328(%rsp), %xmm0
        mulsd   %xmm11, %xmm0
        movsd   232(%rsp), %xmm1
        mulsd   %xmm10, %xmm1
        subsd   %xmm1, %xmm0
        addsd   32(%rsp), %xmm0
        subsd   200(%rsp), %xmm0
        movsd   168(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        movsd   0(%rsp), %xmm2
        mulsd   %xmm10, %xmm2
        subsd   %xmm2, %xmm1
        divsd   %xmm1, %xmm0
        movapd  %xmm0, %xmm12               # q*
        movsd   0(%rsp), %xmm13
        mulsd   %xmm10, %xmm13
        movapd  %xmm12, %xmm1
        subsd   8(%rsp), %xmm1
        mulsd   %xmm1, %xmm13
        addsd   32(%rsp), %xmm13            # p*
        ucomisd %xmm6, %xmm12
        jae     .LstarL
        ucomisd %xmm6, %xmm9
        jae     .LstarR
        jmp     .LuseFR
.LstarL:
        movapd  %xmm8, %xmm14
        movapd  %xmm10, %xmm15
        STAR 0, 224
        jmp     .Lvisc
.LstarR:
        movapd  %xmm9, %xmm14
        movapd  %xmm11, %xmm15
        STAR 168, 320
        jmp     .Lvisc

.LuseFL:
        movupd  264(%rsp), %xmm0
        movupd  %xmm0, 416(%rsp)
        movupd  280(%rsp), %xmm0
        movupd  %xmm0, 432(%rsp)
        movsd   296(%rsp), %xmm0
        movsd   %xmm0, 448(%rsp)
        jmp     .Lvisc
.LuseFR:
        movupd  360(%rsp), %xmm0
        movupd  %xmm0, 416(%rsp)
        movupd  376(%rsp), %xmm0
        movupd  %xmm0, 432(%rsp)
        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 448(%rsp)
        jmp     .Lvisc
.Lzero:
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 416(%rsp)
        movupd  %xmm0, 432(%rsp)
        movsd   %xmm0, 448(%rsp)

.Lvisc:
        lea     3(%r12), %rax
        imul    $56, %rax, %rax
        add     %r14, %rax                  # cell A; B = A+56
        movsd   8(%rax), %xmm0
        subsd   64(%rax), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   480(%rsp), %xmm0            # nu
        # mass
        movsd   (%rax), %xmm1
        subsd   56(%rax), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   416(%rsp), %xmm1
        movsd   %xmm1, (%rbx)
        # momenta
        movsd   (%rax), %xmm1
        mulsd   8(%rax), %xmm1
        movsd   56(%rax), %xmm2
        mulsd   64(%rax), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   424(%rsp), %xmm1
        movsd   %xmm1, 8(%rbx)
        movsd   (%rax), %xmm1
        mulsd   16(%rax), %xmm1
        movsd   56(%rax), %xmm2
        mulsd   72(%rax), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   432(%rsp), %xmm1
        movsd   %xmm1, 16(%rbx)
        movsd   (%rax), %xmm1
        mulsd   24(%rax), %xmm1
        movsd   56(%rax), %xmm2
        mulsd   80(%rax), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   440(%rsp), %xmm1
        movsd   %xmm1, 24(%rbx)
        # energy
        movsd   8(%rax), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rax), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rax), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   .LHALF(%rip), %xmm2
        mulsd   (%rax), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   48(%rax), %xmm2             # E_A
        movsd   64(%rax), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   72(%rax), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        movsd   80(%rax), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        movsd   .LHALF(%rip), %xmm3
        mulsd   56(%rax), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   104(%rax), %xmm3            # E_B
        subsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   448(%rsp), %xmm2
        movsd   %xmm2, 32(%rbx)

        add     $40, %rbx
        inc     %r12
        cmp     %r13, %r12
        jle     .Lface

        add     $536, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size spark_faceflux, .-spark_faceflux
        .section .note.GNU-stack,"",@progbits
