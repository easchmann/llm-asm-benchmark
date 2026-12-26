# ni_faceflux - x86-64 SysV, AT&T syntax
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)

        .equ IM2, 1
        .equ IM1, 2
        .equ I0,  3
        .equ IP1, 4
        .equ IP2, 5

        .equ DENS, 0
        .equ VELX, 1
        .equ VELY, 2
        .equ VELZ, 3
        .equ PRES, 4
        .equ GAMC, 5
        .equ RHOE, 6

        .equ PREVP, 0
        .equ QM,    56
        .equ QP,    112
        .equ S0,    168
        .equ S1,    176
        .equ S2,    184
        .equ S3,    192
        .equ S4,    200
        .equ CP1,   208
        .equ CP2,   216
        .equ CP3,   224
        .equ CM1,   232
        .equ CM2,   240
        .equ CM3,   248
        .equ TV,    256
        .equ UV,    264
        .equ B1,    272
        .equ B2,    280
        .equ B3,    288
        .equ TAU,   296
        .equ W1,    304
        .equ W2,    312
        .equ W3,    320
        .equ SUM,   328
        .equ UP,    336
        .equ UM,    344
        .equ ZV,    352
        .equ AV,    360
        .equ FV,    368
        .equ MV,    376
        .equ ALV,   384
        .equ ARV,   392
        .equ SLV,   400
        .equ SRV,   408
        .equ UL,    416
        .equ UR,    456
        .equ FL,    496
        .equ FR,    536
        .equ US,    576
        .equ LMV,   616
        .equ RMV,   624
        .equ CONTACTV, 632
        .equ PSTARV,   640
        .equ NUV,   648
        .equ UA,    656
        .equ UB,    696
        .equ SRSL,  736
        .equ DENOMV,744

        .equ FRAMESIZE, 768

        .section .rodata
        .balign 16
dabs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

c_2:    .double 2.0
c_3:    .double 3.0
c_4:    .double 4.0
c_5:    .double 5.0
c_6:    .double 6.0
c_7:    .double 7.0
c_11:   .double 11.0
c_01:   .double 0.1
c_03:   .double 0.3
c_06:   .double 0.6
c_085:  .double 0.85
c_075:  .double 0.75
c_05:   .double 0.5
c_1e99: .double 1e-99
c_13:   .double 13.0
c_12:   .double 12.0
c_025:  .double 0.25
c_1e36: .double 1e-36
c_1:    .double 1.0

        .text

        .macro QADDR dst, ireg, ioff3, voff
        leaq \ioff3(\ireg), \dst
        imulq $56, \dst
        addq %r12, \dst
        addq $\voff*8, \dst
        .endm

        .macro CONS qoff, uoff
        movsd \qoff(%rsp), %xmm0
        movsd %xmm0, \uoff(%rsp)
        movsd \qoff+8(%rsp), %xmm1
        movsd %xmm1, %xmm4
        mulsd %xmm0, %xmm1
        movsd %xmm1, \uoff+8(%rsp)
        movsd \qoff+16(%rsp), %xmm2
        movsd %xmm2, %xmm5
        mulsd %xmm0, %xmm2
        movsd %xmm2, \uoff+16(%rsp)
        movsd \qoff+24(%rsp), %xmm3
        movsd %xmm3, %xmm6
        mulsd %xmm0, %xmm3
        movsd %xmm3, \uoff+24(%rsp)
        mulsd %xmm4, %xmm4
        mulsd %xmm5, %xmm5
        mulsd %xmm6, %xmm6
        addsd %xmm5, %xmm4
        addsd %xmm6, %xmm4
        mulsd %xmm0, %xmm4
        mulsd c_05(%rip), %xmm4
        movsd \qoff+48(%rsp), %xmm2
        addsd %xmm2, %xmm4
        movsd %xmm4, \uoff+32(%rsp)
        .endm

        .macro CONSREG reg, uoff
        movsd (\reg), %xmm0
        movsd %xmm0, \uoff(%rsp)
        movsd 8(\reg), %xmm1
        movsd %xmm1, %xmm4
        mulsd %xmm0, %xmm1
        movsd %xmm1, \uoff+8(%rsp)
        movsd 16(\reg), %xmm2
        movsd %xmm2, %xmm5
        mulsd %xmm0, %xmm2
        movsd %xmm2, \uoff+16(%rsp)
        movsd 24(\reg), %xmm3
        movsd %xmm3, %xmm6
        mulsd %xmm0, %xmm3
        movsd %xmm3, \uoff+24(%rsp)
        mulsd %xmm4, %xmm4
        mulsd %xmm5, %xmm5
        mulsd %xmm6, %xmm6
        addsd %xmm5, %xmm4
        addsd %xmm6, %xmm4
        mulsd %xmm0, %xmm4
        mulsd c_05(%rip), %xmm4
        movsd 48(\reg), %xmm2
        addsd %xmm2, %xmm4
        movsd %xmm4, \uoff+32(%rsp)
        .endm

        .macro PHYS qoff, uoff, foff
        movsd \qoff+8(%rsp), %xmm0
        movsd \uoff(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, \foff(%rsp)
        movsd \uoff+8(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd \qoff+32(%rsp), %xmm2
        addsd %xmm2, %xmm1
        movsd %xmm1, \foff+8(%rsp)
        movsd \uoff+16(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, \foff+16(%rsp)
        movsd \uoff+24(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, \foff+24(%rsp)
        movsd \uoff+32(%rsp), %xmm1
        addsd %xmm2, %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, \foff+32(%rsp)
        .endm

        .macro STAR qoff, uoff, boundoff, contactoff, pstaroff, usoff
        movsd \qoff+8(%rsp), %xmm0
        movsd \boundoff(%rsp), %xmm1
        movsd %xmm1, %xmm2
        subsd %xmm0, %xmm1
        movsd \contactoff(%rsp), %xmm3
        subsd %xmm3, %xmm2
        movsd \qoff(%rsp), %xmm4
        mulsd %xmm1, %xmm4
        divsd %xmm2, %xmm4
        movsd %xmm4, \usoff(%rsp)
        movsd \uoff+16(%rsp), %xmm5
        mulsd %xmm1, %xmm5
        divsd %xmm2, %xmm5
        movsd %xmm5, \usoff+16(%rsp)
        movsd \uoff+24(%rsp), %xmm6
        mulsd %xmm1, %xmm6
        divsd %xmm2, %xmm6
        movsd %xmm6, \usoff+24(%rsp)
        mulsd %xmm3, %xmm4
        movsd %xmm4, \usoff+8(%rsp)
        movsd \uoff+32(%rsp), %xmm4
        mulsd %xmm1, %xmm4
        movsd \pstaroff(%rsp), %xmm5
        mulsd %xmm3, %xmm5
        addsd %xmm5, %xmm4
        movsd \qoff+32(%rsp), %xmm5
        mulsd %xmm0, %xmm5
        subsd %xmm5, %xmm4
        divsd %xmm2, %xmm4
        movsd %xmm4, \usoff+32(%rsp)
        .endm

        .macro STARCOMBINE foff, uoff, boundoff, usoff
        xor %esi, %esi
.Lsc\@:
        movsd \usoff(%rsp,%rsi,8), %xmm1
        subsd \uoff(%rsp,%rsi,8), %xmm1
        movsd \boundoff(%rsp), %xmm0
        mulsd %xmm1, %xmm0
        addsd \foff(%rsp,%rsi,8), %xmm0
        movsd %xmm0, (%r8,%rsi,8)
        incq %rsi
        cmpq $5, %rsi
        jl .Lsc\@
        .endm

        .macro COPY5 srcoff
        xor %esi, %esi
.Lc5\@:
        movsd \srcoff(%rsp,%rsi,8), %xmm0
        movsd %xmm0, (%r8,%rsi,8)
        incq %rsi
        cmpq $5, %rsi
        jl .Lc5\@
        .endm

        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15
        sub $FRAMESIZE, %rsp

        mov %rdi, %rbx
        mov %rsi, %r12
        mov %rdx, %r13
        mov %rcx, %rbp
        mov %r8, %r14
        movsd %xmm0, %xmm8
        movsd %xmm1, %xmm9
        movsd %xmm2, %xmm10
        movsd %xmm3, %xmm11

        movsd c_13(%rip), %xmm12
        divsd c_12(%rip), %xmm12
        movsd c_025(%rip), %xmm13
        movsd c_1e36(%rip), %xmm14
        movsd c_1(%rip), %xmm15

        mov $-1, %r15

.Louter:
        cmp %rbx, %r15
        jg .Ldone

        /* flattening */
        QADDR %rax, %r15, IP1, PRES
        movsd (%rax), %xmm0
        QADDR %rax, %r15, IM1, PRES
        movsd (%rax), %xmm1
        subsd %xmm1, %xmm0
        andpd dabs_mask(%rip), %xmm0

        QADDR %rax, %r15, IP2, PRES
        movsd (%rax), %xmm1
        QADDR %rax, %r15, IM2, PRES
        movsd (%rax), %xmm2
        subsd %xmm2, %xmm1
        andpd dabs_mask(%rip), %xmm1
        movsd c_1e99(%rip), %xmm2
        maxsd %xmm2, %xmm1

        movsd %xmm0, %xmm2
        divsd %xmm1, %xmm2

        movsd c_085(%rip), %xmm3
        subsd %xmm2, %xmm3
        movsd c_01(%rip), %xmm4
        divsd %xmm4, %xmm3
        minsd %xmm15, %xmm3
        pxor %xmm4, %xmm4
        maxsd %xmm4, %xmm3
        movsd %xmm3, AV(%rsp)

        QADDR %rax, %r15, I0, GAMC
        movsd (%rax), %xmm4
        QADDR %rax, %r15, I0, PRES
        movsd (%rax), %xmm5
        mulsd %xmm5, %xmm4
        divsd %xmm4, %xmm0
        movsd %xmm0, ZV(%rsp)

        QADDR %rax, %r15, IP1, VELX
        movsd (%rax), %xmm5
        QADDR %rax, %r15, I0, VELX
        movsd (%rax), %xmm6
        ucomisd %xmm6, %xmm5
        jb .Lflat_true
        movsd %xmm15, %xmm0
        jmp .Lflat_done
.Lflat_true:
        movsd c_075(%rip), %xmm0
        movsd ZV(%rsp), %xmm1
        subsd %xmm1, %xmm0
        movsd c_05(%rip), %xmm1
        divsd %xmm1, %xmm0
        minsd %xmm15, %xmm0
        movsd AV(%rsp), %xmm1
        maxsd %xmm1, %xmm0
.Lflat_done:
        minsd %xmm15, %xmm0
        movsd %xmm0, FV(%rsp)

        /* reconstruct */
        leaq IM2(%r15), %rax
        imulq $56, %rax
        addq %r12, %rax
        movq %rax, %r8

        leaq IM1(%r15), %rax
        imulq $56, %rax
        addq %r12, %rax
        movq %rax, %r9

        leaq I0(%r15), %rax
        imulq $56, %rax
        addq %r12, %rax
        movq %rax, %r10

        leaq IP1(%r15), %rax
        imulq $56, %rax
        addq %r12, %rax
        movq %rax, %r11

        leaq IP2(%r15), %rax
        imulq $56, %rax
        addq %r12, %rax
        movq %rax, %rdi

        xor %esi, %esi
.Lrecon_loop:
        movsd (%r8,%rsi,8), %xmm0
        movsd %xmm0, S0(%rsp)
        movsd (%r9,%rsi,8), %xmm0
        movsd %xmm0, S1(%rsp)
        movsd (%r10,%rsi,8), %xmm0
        movsd %xmm0, S2(%rsp)
        movsd (%r11,%rsi,8), %xmm0
        movsd %xmm0, S3(%rsp)
        movsd (%rdi,%rsi,8), %xmm0
        movsd %xmm0, S4(%rsp)

        movsd S0(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        movsd S1(%rsp), %xmm1
        mulsd c_7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd S2(%rsp), %xmm1
        mulsd c_11(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, CP1(%rsp)

        pxor %xmm1, %xmm1
        movsd S1(%rsp), %xmm0
        subsd %xmm0, %xmm1
        movsd S2(%rsp), %xmm0
        mulsd c_5(%rip), %xmm0
        addsd %xmm0, %xmm1
        movsd S3(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        addsd %xmm0, %xmm1
        divsd c_6(%rip), %xmm1
        movsd %xmm1, CP2(%rsp)

        movsd S2(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        movsd S3(%rsp), %xmm1
        mulsd c_5(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd S4(%rsp), %xmm1
        subsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, CP3(%rsp)

        pxor %xmm1, %xmm1
        movsd S0(%rsp), %xmm0
        subsd %xmm0, %xmm1
        movsd S1(%rsp), %xmm0
        mulsd c_5(%rip), %xmm0
        addsd %xmm0, %xmm1
        movsd S2(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        addsd %xmm0, %xmm1
        divsd c_6(%rip), %xmm1
        movsd %xmm1, CM1(%rsp)

        movsd S1(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        movsd S2(%rsp), %xmm1
        mulsd c_5(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd S3(%rsp), %xmm1
        subsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, CM2(%rsp)

        movsd S2(%rsp), %xmm0
        mulsd c_11(%rip), %xmm0
        movsd S3(%rsp), %xmm1
        mulsd c_7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd S4(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, CM3(%rsp)

        movsd S0(%rsp), %xmm0
        movsd S1(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd S2(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, TV(%rsp)
        movsd S0(%rsp), %xmm0
        movsd S1(%rsp), %xmm1
        mulsd c_4(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd S2(%rsp), %xmm1
        mulsd c_3(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, UV(%rsp)
        movsd TV(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd %xmm12, %xmm0
        movsd UV(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        mulsd %xmm13, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, B1(%rsp)

        movsd S1(%rsp), %xmm0
        movsd S2(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd S3(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, TV(%rsp)
        movsd S1(%rsp), %xmm0
        movsd S3(%rsp), %xmm1
        subsd %xmm1, %xmm0
        movsd %xmm0, UV(%rsp)
        movsd TV(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd %xmm12, %xmm0
        movsd UV(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        mulsd %xmm13, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, B2(%rsp)

        movsd S2(%rsp), %xmm0
        movsd S3(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd S4(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, TV(%rsp)
        movsd S2(%rsp), %xmm0
        mulsd c_3(%rip), %xmm0
        movsd S3(%rsp), %xmm1
        mulsd c_4(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd S4(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, UV(%rsp)
        movsd TV(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd %xmm12, %xmm0
        movsd UV(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        mulsd %xmm13, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, B3(%rsp)

        movsd B1(%rsp), %xmm0
        movsd B3(%rsp), %xmm1
        subsd %xmm1, %xmm0
        andpd dabs_mask(%rip), %xmm0
        movsd %xmm0, TAU(%rsp)

        movsd B1(%rsp), %xmm0
        addsd %xmm14, %xmm0
        movsd TAU(%rsp), %xmm1
        divsd %xmm0, %xmm1
        addsd %xmm15, %xmm1
        movsd %xmm1, B1(%rsp)

        movsd B2(%rsp), %xmm0
        addsd %xmm14, %xmm0
        movsd TAU(%rsp), %xmm1
        divsd %xmm0, %xmm1
        addsd %xmm15, %xmm1
        movsd %xmm1, B2(%rsp)

        movsd B3(%rsp), %xmm0
        addsd %xmm14, %xmm0
        movsd TAU(%rsp), %xmm1
        divsd %xmm0, %xmm1
        addsd %xmm15, %xmm1
        movsd %xmm1, B3(%rsp)

        movsd B1(%rsp), %xmm0
        mulsd c_01(%rip), %xmm0
        movsd %xmm0, W1(%rsp)
        movsd B2(%rsp), %xmm0
        mulsd c_06(%rip), %xmm0
        movsd %xmm0, W2(%rsp)
        movsd B3(%rsp), %xmm0
        mulsd c_03(%rip), %xmm0
        movsd %xmm0, W3(%rsp)
        movsd W1(%rsp), %xmm0
        addsd W2(%rsp), %xmm0
        addsd W3(%rsp), %xmm0
        movsd %xmm0, SUM(%rsp)

        movsd W1(%rsp), %xmm0
        divsd SUM(%rsp), %xmm0
        mulsd CP1(%rsp), %xmm0
        movsd W2(%rsp), %xmm1
        divsd SUM(%rsp), %xmm1
        mulsd CP2(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd W3(%rsp), %xmm1
        divsd SUM(%rsp), %xmm1
        mulsd CP3(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, UP(%rsp)

        movsd B1(%rsp), %xmm0
        mulsd c_03(%rip), %xmm0
        movsd %xmm0, W1(%rsp)
        movsd B2(%rsp), %xmm0
        mulsd c_06(%rip), %xmm0
        movsd %xmm0, W2(%rsp)
        movsd B3(%rsp), %xmm0
        mulsd c_01(%rip), %xmm0
        movsd %xmm0, W3(%rsp)
        movsd W1(%rsp), %xmm0
        addsd W2(%rsp), %xmm0
        addsd W3(%rsp), %xmm0
        movsd %xmm0, SUM(%rsp)

        movsd W1(%rsp), %xmm0
        divsd SUM(%rsp), %xmm0
        mulsd CM1(%rsp), %xmm0
        movsd W2(%rsp), %xmm1
        divsd SUM(%rsp), %xmm1
        mulsd CM2(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd W3(%rsp), %xmm1
        divsd SUM(%rsp), %xmm1
        mulsd CM3(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, UM(%rsp)

        movsd FV(%rsp), %xmm0
        movsd %xmm15, %xmm2
        subsd %xmm0, %xmm2
        movsd UM(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd S2(%rsp), %xmm3
        mulsd %xmm2, %xmm3
        addsd %xmm3, %xmm1
        movsd %xmm1, UM(%rsp)

        movsd UP(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd S2(%rsp), %xmm3
        mulsd %xmm2, %xmm3
        addsd %xmm3, %xmm1
        movsd %xmm1, UP(%rsp)

        movsd UP(%rsp), %xmm0
        movsd S2(%rsp), %xmm1
        subsd %xmm1, %xmm0
        movsd S2(%rsp), %xmm1
        movsd UM(%rsp), %xmm2
        subsd %xmm2, %xmm1
        mulsd %xmm1, %xmm0
        pxor %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe .Lmono_set
        jmp .Lmono_done
.Lmono_set:
        movsd S2(%rsp), %xmm0
        movsd %xmm0, UM(%rsp)
        movsd %xmm0, UP(%rsp)
.Lmono_done:

        movsd UM(%rsp), %xmm0
        movsd %xmm0, QM(%rsp,%rsi,8)
        movsd UP(%rsp), %xmm0
        movsd %xmm0, QP(%rsp,%rsi,8)

        incq %rsi
        cmpq $7, %rsi
        jl .Lrecon_loop

        movsd QM+DENS*8(%rsp), %xmm0
        maxsd %xmm9, %xmm0
        movsd %xmm0, QM+DENS*8(%rsp)
        movsd QM+PRES*8(%rsp), %xmm0
        maxsd %xmm10, %xmm0
        movsd %xmm0, QM+PRES*8(%rsp)
        movsd QP+DENS*8(%rsp), %xmm0
        maxsd %xmm9, %xmm0
        movsd %xmm0, QP+DENS*8(%rsp)
        movsd QP+PRES*8(%rsp), %xmm0
        maxsd %xmm10, %xmm0
        movsd %xmm0, QP+PRES*8(%rsp)

        /* face */
        cmp $0, %r15
        jl .Lno_face

        mov %r15, %rax
        imulq $40, %rax
        leaq (%r14,%rax), %r8

        xor %r9d, %r9d
        cmp $0, %rbp
        je .Lhll_flag_done
        movq (%r13,%r15,8), %rax
        movq 8(%r13,%r15,8), %rcx
        orq %rcx, %rax
        je .Lhll_flag_done
        mov $1, %r9d
.Lhll_flag_done:

        movsd PREVP+DENS*8(%rsp), %xmm0
        movsd QM+DENS*8(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd PREVP+PRES*8(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd QM+PRES*8(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, MV(%rsp)
        ucomisd %xmm8, %xmm0
        jb .Lflux_zero

        movsd PREVP+GAMC*8(%rsp), %xmm0
        mulsd PREVP+PRES*8(%rsp), %xmm0
        divsd PREVP+DENS*8(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, ALV(%rsp)

        movsd QM+GAMC*8(%rsp), %xmm0
        mulsd QM+PRES*8(%rsp), %xmm0
        divsd QM+DENS*8(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, ARV(%rsp)

        movsd PREVP+VELX*8(%rsp), %xmm0
        subsd ALV(%rsp), %xmm0
        movsd QM+VELX*8(%rsp), %xmm1
        subsd ARV(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, SLV(%rsp)

        movsd PREVP+VELX*8(%rsp), %xmm0
        addsd ALV(%rsp), %xmm0
        movsd QM+VELX*8(%rsp), %xmm1
        addsd ARV(%rsp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, SRV(%rsp)

        CONS PREVP, UL
        CONS QM, UR
        PHYS PREVP, UL, FL
        PHYS QM, UR, FR

        cmp $0, %r9
        jne .Lhll_branch

        movsd SLV(%rsp), %xmm0
        pxor %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae .Lcopy_fl
        movsd SRV(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb .Lcopy_fr

        movsd SLV(%rsp), %xmm0
        subsd PREVP+VELX*8(%rsp), %xmm0
        movsd PREVP+DENS*8(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        movsd %xmm0, LMV(%rsp)

        movsd SRV(%rsp), %xmm0
        subsd QM+VELX*8(%rsp), %xmm0
        movsd QM+DENS*8(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        movsd %xmm0, RMV(%rsp)

        movsd RMV(%rsp), %xmm0
        mulsd QM+VELX*8(%rsp), %xmm0
        movsd LMV(%rsp), %xmm1
        mulsd PREVP+VELX*8(%rsp), %xmm1
        subsd %xmm1, %xmm0
        addsd PREVP+PRES*8(%rsp), %xmm0
        subsd QM+PRES*8(%rsp), %xmm0
        movsd RMV(%rsp), %xmm1
        subsd LMV(%rsp), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, CONTACTV(%rsp)

        movsd CONTACTV(%rsp), %xmm0
        subsd PREVP+VELX*8(%rsp), %xmm0
        mulsd LMV(%rsp), %xmm0
        addsd PREVP+PRES*8(%rsp), %xmm0
        movsd %xmm0, PSTARV(%rsp)

        movsd CONTACTV(%rsp), %xmm0
        pxor %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae .Lstar_left

        STAR QM, UR, SRV, CONTACTV, PSTARV, US
        STARCOMBINE FR, UR, SRV, US
        jmp .Lface_done

.Lstar_left:
        STAR PREVP, UL, SLV, CONTACTV, PSTARV, US
        STARCOMBINE FL, UL, SLV, US
        jmp .Lface_done

.Lcopy_fl:
        COPY5 FL
        jmp .Lface_done
.Lcopy_fr:
        COPY5 FR
        jmp .Lface_done

.Lhll_branch:
        movsd SLV(%rsp), %xmm0
        pxor %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja .Lhll_copy_fl
        movsd SRV(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb .Lhll_copy_fr

        movsd SRV(%rsp), %xmm0
        movsd SLV(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        movsd %xmm0, SRSL(%rsp)
        movsd SRV(%rsp), %xmm0
        subsd SLV(%rsp), %xmm0
        movsd %xmm0, DENOMV(%rsp)

        xor %esi, %esi
.Lhllblend_loop:
        movsd SRV(%rsp), %xmm0
        mulsd FL(%rsp,%rsi,8), %xmm0
        movsd SLV(%rsp), %xmm1
        mulsd FR(%rsp,%rsi,8), %xmm1
        subsd %xmm1, %xmm0
        movsd SRSL(%rsp), %xmm1
        movsd UR(%rsp,%rsi,8), %xmm2
        subsd UL(%rsp,%rsi,8), %xmm2
        mulsd %xmm1, %xmm2
        addsd %xmm2, %xmm0
        movsd DENOMV(%rsp), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, (%r8,%rsi,8)
        incq %rsi
        cmpq $5, %rsi
        jl .Lhllblend_loop
        jmp .Lface_done

.Lhll_copy_fl:
        COPY5 FL
        jmp .Lface_done
.Lhll_copy_fr:
        COPY5 FR
        jmp .Lface_done

.Lflux_zero:
        pxor %xmm0, %xmm0
        movsd %xmm0, (%r8)
        movsd %xmm0, 8(%r8)
        movsd %xmm0, 16(%r8)
        movsd %xmm0, 24(%r8)
        movsd %xmm0, 32(%r8)

.Lface_done:
        pxor %xmm0, %xmm0
        ucomisd %xmm0, %xmm11
        je .Lno_visc

        leaq IM1(%r15), %rax
        imulq $56, %rax
        addq %r12, %rax
        movq %rax, %r9

        leaq I0(%r15), %rax
        imulq $56, %rax
        addq %r12, %rax
        movq %rax, %r10

        movsd 8(%r9), %xmm0
        movsd 8(%r10), %xmm1
        subsd %xmm1, %xmm0
        pxor %xmm1, %xmm1
        maxsd %xmm1, %xmm0
        mulsd %xmm11, %xmm0
        movsd %xmm0, NUV(%rsp)

        CONSREG %r9, UA
        CONSREG %r10, UB

        xor %esi, %esi
.Lvisc_loop:
        movsd (%r8,%rsi,8), %xmm0
        movsd UA(%rsp,%rsi,8), %xmm1
        subsd UB(%rsp,%rsi,8), %xmm1
        mulsd NUV(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, (%r8,%rsi,8)
        incq %rsi
        cmpq $5, %rsi
        jl .Lvisc_loop

.Lno_visc:
.Lno_face:
        xor %esi, %esi
.Lcopyqp_loop:
        movsd QP(%rsp,%rsi,8), %xmm0
        movsd %xmm0, PREVP(%rsp,%rsi,8)
        incq %rsi
        cmpq $7, %rsi
        jl .Lcopyqp_loop

        addq $1, %r15
        jmp .Louter

.Ldone:
        add $FRAMESIZE, %rsp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret

        .size ni_faceflux, . - ni_faceflux
