    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# ---------------------------------------------------------------
# flattening coefficient for cell at %rax -> %xmm15
# ---------------------------------------------------------------
.macro FLATJ off
    movsd   32+\off+56(%rax), %xmm0
    subsd   32+\off-56(%rax), %xmm0
    andpd   .Labs(%rip), %xmm0
    movsd   32+\off+112(%rax), %xmm1
    subsd   32+\off-112(%rax), %xmm1
    andpd   .Labs(%rip), %xmm1
    maxsd   .C1e99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .C085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    movsd   .C085(%rip), %xmm4
    subsd   .C075(%rip), %xmm4
    divsd   %xmm4, %xmm3
    minsd   .Cone(%rip), %xmm3
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm3
    movsd   40+\off(%rax), %xmm6
    mulsd   32+\off(%rax), %xmm6
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .C075(%rip), %xmm8
    subsd   %xmm7, %xmm8
    movsd   .C075(%rip), %xmm9
    subsd   .C025(%rip), %xmm9
    divsd   %xmm9, %xmm8
    minsd   .Cone(%rip), %xmm8
    maxsd   %xmm3, %xmm8
    movsd   8+\off+56(%rax), %xmm10
    movsd   8+\off-56(%rax), %xmm11
    cmpltsd %xmm11, %xmm10
    andpd   %xmm10, %xmm8
    movsd   .Cone(%rip), %xmm12
    andnpd  %xmm12, %xmm10
    orpd    %xmm10, %xmm8
    minsd   %xmm8, %xmm15
.endm

.macro FLAT
    movsd   .Cone(%rip), %xmm15
    FLATJ   -56
    FLATJ   0
    FLATJ   56
.endm

# ---------------------------------------------------------------
# reconstruction of cell at %rax: right -> RD(%rsp), left -> LD(%rsp)
# ---------------------------------------------------------------
.macro RECON RD, LD
    FLAT
    xor     %r11d, %r11d
.Lrl\@:
    movsd   -112(%rax,%r11), %xmm0
    movsd   -56(%rax,%r11), %xmm1
    movsd   (%rax,%r11), %xmm2
    movsd   56(%rax,%r11), %xmm3
    movsd   112(%rax,%r11), %xmm4
    # b1
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .C1312(%rip), %xmm6
    movapd  %xmm1, %xmm7
    mulsd   .C4(%rip), %xmm7
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   .C3(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .C025(%rip), %xmm8
    addsd   %xmm8, %xmm6
    # b2
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .C1312(%rip), %xmm7
    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .C025(%rip), %xmm8
    addsd   %xmm8, %xmm7
    # b3
    movapd  %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm8
    subsd   %xmm5, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .C1312(%rip), %xmm8
    movapd  %xmm2, %xmm9
    mulsd   .C3(%rip), %xmm9
    movapd  %xmm3, %xmm10
    mulsd   .C4(%rip), %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .C025(%rip), %xmm9
    addsd   %xmm9, %xmm8
    # tau
    movapd  %xmm6, %xmm5
    subsd   %xmm8, %xmm5
    andpd   .Labs(%rip), %xmm5
    # c1,c2,c3 -> xmm9,xmm10,xmm5
    movapd  %xmm5, %xmm9
    addsd   .C1e36(%rip), %xmm6
    divsd   %xmm6, %xmm9
    addsd   .Cone(%rip), %xmm9
    movapd  %xmm5, %xmm10
    addsd   .C1e36(%rip), %xmm7
    divsd   %xmm7, %xmm10
    addsd   .Cone(%rip), %xmm10
    addsd   .C1e36(%rip), %xmm8
    divsd   %xmm8, %xmm5
    addsd   .Cone(%rip), %xmm5
    # right weights
    movapd  %xmm9, %xmm6
    mulsd   .Cd01(%rip), %xmm6
    movapd  %xmm10, %xmm7
    mulsd   .Cd06(%rip), %xmm7
    movapd  %xmm5, %xmm8
    mulsd   .Cd03(%rip), %xmm8
    movapd  %xmm6, %xmm11
    addsd   %xmm7, %xmm11
    addsd   %xmm8, %xmm11
    divsd   %xmm11, %xmm6
    divsd   %xmm11, %xmm7
    divsd   %xmm11, %xmm8
    # right value -> xmm11
    movapd  %xmm0, %xmm11
    addsd   %xmm11, %xmm11
    movapd  %xmm1, %xmm12
    mulsd   .C7(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movapd  %xmm2, %xmm12
    mulsd   .C11(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm6, %xmm11
    divsd   .C6(%rip), %xmm11
    movapd  %xmm2, %xmm12
    mulsd   .C5(%rip), %xmm12
    subsd   %xmm1, %xmm12
    movapd  %xmm3, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm7, %xmm12
    divsd   .C6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm2, %xmm12
    addsd   %xmm12, %xmm12
    movapd  %xmm3, %xmm13
    mulsd   .C5(%rip), %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm4, %xmm12
    mulsd   %xmm8, %xmm12
    divsd   .C6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    # left weights
    movapd  %xmm9, %xmm6
    mulsd   .Cd03(%rip), %xmm6
    movapd  %xmm10, %xmm7
    mulsd   .Cd06(%rip), %xmm7
    movapd  %xmm5, %xmm8
    mulsd   .Cd01(%rip), %xmm8
    movapd  %xmm6, %xmm12
    addsd   %xmm7, %xmm12
    addsd   %xmm8, %xmm12
    divsd   %xmm12, %xmm6
    divsd   %xmm12, %xmm7
    divsd   %xmm12, %xmm8
    # left value -> xmm12
    movapd  %xmm1, %xmm12
    mulsd   .C5(%rip), %xmm12
    subsd   %xmm0, %xmm12
    movapd  %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm6, %xmm12
    divsd   .C6(%rip), %xmm12
    movapd  %xmm1, %xmm13
    addsd   %xmm13, %xmm13
    movapd  %xmm2, %xmm14
    mulsd   .C5(%rip), %xmm14
    addsd   %xmm14, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   %xmm7, %xmm13
    divsd   .C6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   .C11(%rip), %xmm13
    movapd  %xmm3, %xmm14
    mulsd   .C7(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movapd  %xmm4, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm8, %xmm13
    divsd   .C6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    # blend with flat
    movsd   .Cone(%rip), %xmm6
    subsd   %xmm15, %xmm6
    mulsd   %xmm2, %xmm6
    mulsd   %xmm15, %xmm11
    addsd   %xmm6, %xmm11
    mulsd   %xmm15, %xmm12
    addsd   %xmm6, %xmm12
    movapd  %xmm11, %xmm7
    subsd   %xmm2, %xmm7
    movapd  %xmm2, %xmm8
    subsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm7
    xorpd   %xmm8, %xmm8
    cmplesd %xmm8, %xmm7
    movapd  %xmm7, %xmm8
    andpd   %xmm2, %xmm8
    movapd  %xmm7, %xmm6
    andnpd  %xmm11, %xmm7
    orpd    %xmm8, %xmm7
    andnpd  %xmm12, %xmm6
    orpd    %xmm8, %xmm6
    movsd   %xmm7, \RD(%rsp,%r11)
    movsd   %xmm6, \LD(%rsp,%r11)
    add     $8, %r11
    cmp     $56, %r11
    jne     .Lrl\@
    # floors
    movsd   \RD(%rsp), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, \RD(%rsp)
    movsd   \RD+32(%rsp), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, \RD+32(%rsp)
    movsd   \LD(%rsp), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, \LD(%rsp)
    movsd   \LD+32(%rsp), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, \LD+32(%rsp)
.endm

.macro CHKTINY off
    movsd   \off(%rsp), %xmm1
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jbe     1f
    movsd   (%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    ja      .Lzero
1:
.endm

.macro CE B, CS, ES
    movsd   \B+40(%rsp), %xmm0
    mulsd   \B+32(%rsp), %xmm0
    divsd   \B+0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, \CS(%rsp)
    movsd   \B+8(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   \B+16(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   \B+24(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   .Chalf(%rip), %xmm2
    mulsd   \B+0(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   \B+48(%rsp), %xmm2
    movsd   %xmm2, \ES(%rsp)
.endm

# conserved U and flux F component I of state at B
.macro UF B, ES, I, U, F
 .if \I == 0
    movsd   \B+0(%rsp), \U
    movapd  \U, \F
    mulsd   \B+8(%rsp), \F
 .elseif \I == 1
    movsd   \B+0(%rsp), \U
    mulsd   \B+8(%rsp), \U
    movapd  \U, \F
    mulsd   \B+8(%rsp), \F
    addsd   \B+32(%rsp), \F
 .elseif \I == 2
    movsd   \B+0(%rsp), \U
    mulsd   \B+16(%rsp), \U
    movsd   \B+0(%rsp), \F
    mulsd   \B+8(%rsp), \F
    mulsd   \B+16(%rsp), \F
 .elseif \I == 3
    movsd   \B+0(%rsp), \U
    mulsd   \B+24(%rsp), \U
    movsd   \B+0(%rsp), \F
    mulsd   \B+8(%rsp), \F
    mulsd   \B+24(%rsp), \F
 .else
    movsd   \ES(%rsp), \U
    movapd  \U, \F
    addsd   \B+32(%rsp), \F
    mulsd   \B+8(%rsp), \F
 .endif
.endm

.macro FK B, ES, I
    UF      \B, \ES, \I, %xmm0, %xmm1
    movsd   %xmm1, 248+8*\I(%rsp)
.endm

.macro STARC B, ES, SS, I
    movsd   \SS(%rsp), %xmm3
    movsd   336(%rsp), %xmm4
    movsd   344(%rsp), %xmm7
    movapd  %xmm3, %xmm5
    subsd   %xmm4, %xmm5
    movapd  %xmm3, %xmm6
    subsd   \B+8(%rsp), %xmm6
    UF      \B, \ES, \I, %xmm0, %xmm1
 .if \I == 0
    movsd   \B+0(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    divsd   %xmm5, %xmm2
 .elseif \I == 1
    movsd   \B+0(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    divsd   %xmm5, %xmm2
    mulsd   %xmm4, %xmm2
 .elseif \I == 2
    movsd   \B+0(%rsp), %xmm2
    mulsd   \B+16(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    divsd   %xmm5, %xmm2
 .elseif \I == 3
    movsd   \B+0(%rsp), %xmm2
    mulsd   \B+24(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    divsd   %xmm5, %xmm2
 .else
    movsd   \ES(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    divsd   %xmm5, %xmm2
    movapd  %xmm7, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   \B+32(%rsp), %xmm9
    mulsd   \B+8(%rsp), %xmm9
    subsd   %xmm9, %xmm8
    divsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm2
 .endif
    subsd   %xmm0, %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 248+8*\I(%rsp)
.endm

.macro CC D, I, R, T
 .if \I == 0
    movsd   \D+0(%r14), \R
 .elseif \I == 1
    movsd   \D+0(%r14), \R
    mulsd   \D+8(%r14), \R
 .elseif \I == 2
    movsd   \D+0(%r14), \R
    mulsd   \D+16(%r14), \R
 .elseif \I == 3
    movsd   \D+0(%r14), \R
    mulsd   \D+24(%r14), \R
 .else
    movsd   \D+8(%r14), \R
    mulsd   \R, \R
    movsd   \D+16(%r14), \T
    mulsd   \T, \T
    addsd   \T, \R
    movsd   \D+24(%r14), \T
    mulsd   \T, \T
    addsd   \T, \R
    movsd   \D+0(%r14), \T
    mulsd   .Chalf(%rip), \T
    mulsd   \T, \R
    addsd   \D+48(%r14), \R
 .endif
.endm

spark_faceflux:
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $360, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    mov     %rdi, %r15
    mov     %rcx, %r13
    mov     %r8, %r9
    # cell -1: right state -> Ls
    lea     168(%rsi), %rax
    RECON   64, 128
    xor     %r12d, %r12d
    lea     224(%rsi), %r14
.Lloop:
    mov     %r14, %rax
    RECON   192, 128
    CHKTINY 64
    CHKTINY 128
    CHKTINY 96
    CHKTINY 160
    CE      64, 288, 304
    CE      128, 296, 312
    movsd   72(%rsp), %xmm0
    subsd   288(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    subsd   296(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp)
    movsd   72(%rsp), %xmm0
    addsd   288(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    addsd   296(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 328(%rsp)
    test    %r13, %r13
    jz      .Lhllc
    cmpq    $0, (%rdx,%r12,8)
    jne     .Lhll
    cmpq    $0, 8(%rdx,%r12,8)
    je      .Lhllc
.Lhll:
    xorpd   %xmm1, %xmm1
    movsd   320(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .LFL
    movsd   328(%rsp), %xmm0
    ucomisd %xmm0, %xmm1
    ja      .LFR
.irp i,0,1,2,3,4
    UF      64, 304, \i, %xmm0, %xmm1
    UF      128, 312, \i, %xmm2, %xmm3
    movsd   328(%rsp), %xmm4
    movsd   320(%rsp), %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm1
    mulsd   %xmm5, %xmm3
    subsd   %xmm3, %xmm1
    addsd   %xmm6, %xmm1
    movapd  %xmm4, %xmm7
    subsd   %xmm5, %xmm7
    divsd   %xmm7, %xmm1
    movsd   %xmm1, 248+8*\i(%rsp)
.endr
    jmp     .Lvisc
.Lhllc:
    xorpd   %xmm1, %xmm1
    movsd   320(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .LFL
    movsd   328(%rsp), %xmm0
    subsd   136(%rsp), %xmm0
    movsd   320(%rsp), %xmm1
    subsd   72(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   136(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   64(%rsp), %xmm3
    mulsd   72(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    addsd   96(%rsp), %xmm2
    subsd   160(%rsp), %xmm2
    movsd   128(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   64(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm2
    movapd  %xmm5, %xmm6
    movapd  %xmm2, %xmm7
    subsd   72(%rsp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   96(%rsp), %xmm6
    movsd   %xmm2, 336(%rsp)
    movsd   %xmm6, 344(%rsp)
    xorpd   %xmm8, %xmm8
    ucomisd %xmm8, %xmm2
    jae     .LsL
    movsd   328(%rsp), %xmm0
    ucomisd %xmm8, %xmm0
    jae     .LsR
    jmp     .LFR
.LsL:
.irp i,0,1,2,3,4
    STARC   64, 304, 320, \i
.endr
    jmp     .Lvisc
.LsR:
.irp i,0,1,2,3,4
    STARC   128, 312, 328, \i
.endr
    jmp     .Lvisc
.LFL:
.irp i,0,1,2,3,4
    FK      64, 304, \i
.endr
    jmp     .Lvisc
.LFR:
.irp i,0,1,2,3,4
    FK      128, 312, \i
.endr
    jmp     .Lvisc
.Lzero:
    xorpd   %xmm0, %xmm0
.irp i,0,1,2,3,4
    movsd   %xmm0, 248+8*\i(%rsp)
.endr
.Lvisc:
    movsd   -48(%r14), %xmm0
    subsd   8(%r14), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   24(%rsp), %xmm0
.irp i,0,1,2,3,4
    CC      -56, \i, %xmm1, %xmm3
    CC      0, \i, %xmm2, %xmm3
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   248+8*\i(%rsp), %xmm1
    movsd   %xmm1, 8*\i(%r9)
.endr
.irp k,0,1,2,3,4,5,6
    movsd   192+8*\k(%rsp), %xmm0
    movsd   %xmm0, 64+8*\k(%rsp)
.endr
    add     $56, %r14
    add     $40, %r9
    inc     %r12
    cmp     %r15, %r12
    jle     .Lloop
    add     $360, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
.Labs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
.Cone:  .double 1.0
.Chalf: .double 0.5
.C1e99: .double 1e-99
.C1e36: .double 1e-36
.C085:  .double 0.85
.C075:  .double 0.75
.C025:  .double 0.25
.C1312: .double 1.083333333333333333333
.C3:    .double 3.0
.C4:    .double 4.0
.C5:    .double 5.0
.C6:    .double 6.0
.C7:    .double 7.0
.C11:   .double 11.0
.Cd01:  .double 0.1
.Cd03:  .double 0.3
.Cd06:  .double 0.6

    .section .note.GNU-stack,"",@progbits
