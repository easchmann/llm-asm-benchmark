    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

.macro UVEC off, reg, uo
    movsd   \off(\reg), %xmm0
    movsd   \off+8(\reg), %xmm1
    movsd   \off+16(\reg), %xmm2
    movsd   \off+24(\reg), %xmm3
    movsd   \off+32(\reg), %xmm4
    movsd   %xmm0, \uo(%rsp)
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, \uo+8(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, \uo+16(%rsp)
    movapd  %xmm0, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, \uo+24(%rsp)
    movapd  %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movsd   K05(%rip), %xmm10
    mulsd   %xmm0, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   \off+48(\reg), %xmm10
    movsd   %xmm10, \uo+32(%rsp)
.endm

.macro FVEC uo, fo
    movsd   \uo(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, \fo(%rsp)
    movsd   \uo+8(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, \fo+8(%rsp)
    movsd   \uo+16(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, \fo+16(%rsp)
    movsd   \uo+24(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, \fo+24(%rsp)
    movsd   \uo+32(%rsp), %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, \fo+32(%rsp)
.endm

.macro COPY5 s
    movsd   \s(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)
    movsd   \s+8(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)
    movsd   \s+16(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)
    movsd   \s+24(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)
    movsd   \s+32(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)
.endm

.macro HLL i
    movapd  %xmm10, %xmm0
    mulsd   280+8*\i(%rsp), %xmm0
    movapd  %xmm11, %xmm1
    mulsd   320+8*\i(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   240+8*\i(%rsp), %xmm2
    subsd   200+8*\i(%rsp), %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, 360+8*\i(%rsp)
.endm

.macro HC o
    subsd   \o(%r9), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   \o(%r10), %xmm0
    movsd   %xmm0, 360+\o(%rsp)
.endm

.macro CLAMP o, k
    movsd   \o(%rsp), %xmm0
    maxsd   \k(%rsp), %xmm0
    movsd   %xmm0, \o(%rsp)
.endm

.macro VISC i
    movsd   200+8*\i(%rsp), %xmm1
    subsd   240+8*\i(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   360+8*\i(%rsp), %xmm1
    movsd   %xmm1, 360+8*\i(%rsp)
.endm

ni_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $440, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    leaq    112(%rsi), %rbp
    movq    %rdx, %r14
    leaq    1(%rdi), %r13
    movq    %rcx, %r15
    movq    %r8, %rbx
.Lloop:
    movq    %rbp, %rdi
    leaq    144(%rsp), %rdx
    leaq    88(%rsp), %rcx
    call    .Lrecon
    leaq    56(%rbp), %rdi
    leaq    32(%rsp), %rdx
    leaq    144(%rsp), %rcx
    call    .Lrecon
    CLAMP   88, 8
    CLAMP   120, 16
    CLAMP   32, 8
    CLAMP   64, 16
    movsd   32(%rsp), %xmm0
    minsd   88(%rsp), %xmm0
    minsd   64(%rsp), %xmm0
    minsd   120(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    ja      .Lzero
    movsd   128(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0
    divsd   88(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    divsd   32(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   96(%rsp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   40(%rsp), %xmm3
    subsd   %xmm1, %xmm3
    minsd   %xmm3, %xmm2
    movsd   %xmm2, 400(%rsp)
    movsd   96(%rsp), %xmm4
    addsd   %xmm0, %xmm4
    movsd   40(%rsp), %xmm5
    addsd   %xmm1, %xmm5
    maxsd   %xmm5, %xmm4
    movsd   %xmm4, 408(%rsp)
    UVEC    88, %rsp, 200
    FVEC    200, 280
    UVEC    32, %rsp, 240
    FVEC    240, 320
    testq   %r15, %r15
    jz      .Lnonhyb
    cmpq    $0, (%r14)
    jne     .Lhyb
    cmpq    $0, 8(%r14)
    je      .Lnonhyb
.Lhyb:
    movsd   400(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .LcopyL
    movsd   408(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .LcopyR
    movsd   408(%rsp), %xmm10
    movsd   400(%rsp), %xmm11
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12
    movapd  %xmm10, %xmm13
    mulsd   %xmm11, %xmm13
    HLL 0
    HLL 1
    HLL 2
    HLL 3
    HLL 4
    jmp     .Lvisc
.Lnonhyb:
    movsd   400(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .LcopyL
    movsd   408(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .LcopyR
    movsd   400(%rsp), %xmm10
    movsd   408(%rsp), %xmm11
    movapd  %xmm10, %xmm0
    subsd   96(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movapd  %xmm11, %xmm1
    subsd   40(%rsp), %xmm1
    mulsd   32(%rsp), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   40(%rsp), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   96(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    addsd   120(%rsp), %xmm2
    subsd   64(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    divsd   %xmm3, %xmm2
    movapd  %xmm2, %xmm3
    subsd   96(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   120(%rsp), %xmm3
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm2
    jae     .LkL
    leaq    32(%rsp), %r8
    leaq    240(%rsp), %r9
    leaq    320(%rsp), %r10
    movapd  %xmm11, %xmm10
    jmp     .LkDone
.LkL:
    leaq    88(%rsp), %r8
    leaq    200(%rsp), %r9
    leaq    280(%rsp), %r10
.LkDone:
    movapd  %xmm10, %xmm4
    subsd   8(%r8), %xmm4
    movapd  %xmm10, %xmm5
    subsd   %xmm2, %xmm5
    movsd   (%r9), %xmm0
    mulsd   %xmm4, %xmm0
    divsd   %xmm5, %xmm0
    movapd  %xmm0, %xmm6
    HC 0
    movapd  %xmm6, %xmm0
    mulsd   %xmm2, %xmm0
    HC 8
    movsd   16(%r9), %xmm0
    mulsd   %xmm4, %xmm0
    divsd   %xmm5, %xmm0
    HC 16
    movsd   24(%r9), %xmm0
    mulsd   %xmm4, %xmm0
    divsd   %xmm5, %xmm0
    HC 24
    movsd   32(%r9), %xmm0
    mulsd   %xmm4, %xmm0
    movapd  %xmm3, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%r8), %xmm1
    mulsd   8(%r8), %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    HC 32
    jmp     .Lvisc
.LcopyL:
    COPY5 280
    jmp     .Lvisc
.LcopyR:
    COPY5 320
    jmp     .Lvisc
.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 360(%rsp)
    movsd   %xmm0, 368(%rsp)
    movsd   %xmm0, 376(%rsp)
    movsd   %xmm0, 384(%rsp)
    movsd   %xmm0, 392(%rsp)
.Lvisc:
    movsd   24(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lstore
    UVEC    0, %rbp, 200
    UVEC    56, %rbp, 240
    movsd   8(%rbp), %xmm0
    subsd   64(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   24(%rsp), %xmm0
    VISC 0
    VISC 1
    VISC 2
    VISC 3
    VISC 4
.Lstore:
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 0(%rbx)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 8(%rbx)
    movsd   376(%rsp), %xmm0
    movsd   %xmm0, 16(%rbx)
    movsd   384(%rsp), %xmm0
    movsd   %xmm0, 24(%rbx)
    movsd   392(%rsp), %xmm0
    movsd   %xmm0, 32(%rbx)
    addq    $40, %rbx
    addq    $56, %rbp
    addq    $8, %r14
    decq    %r13
    jnz     .Lloop
    addq    $440, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# rdi = cell c pointer, rdx = out l[7], rcx = out r[7]
.Lrecon:
    movsd   88(%rdi), %xmm0
    subsd   -24(%rdi), %xmm0
    andpd   KABS(%rip), %xmm0
    movsd   144(%rdi), %xmm1
    subsd   -80(%rdi), %xmm1
    andpd   KABS(%rip), %xmm1
    maxsd   K1e99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   40(%rdi), %xmm3
    mulsd   32(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    movsd   K085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   K010(%rip), %xmm5
    minsd   K1(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   K1(%rip), %xmm15
    movsd   8(%rdi), %xmm7
    comisd  64(%rdi), %xmm7
    jbe     1f
    movsd   K075(%rip), %xmm8
    subsd   %xmm4, %xmm8
    divsd   K05(%rip), %xmm8
    minsd   K1(%rip), %xmm8
    maxsd   %xmm5, %xmm8
    minsd   K1(%rip), %xmm8
    movapd  %xmm8, %xmm15
1:
    movq    %rdi, %rax
    leaq    56(%rdi), %r9
2:
    movsd   -112(%rax), %xmm0
    movsd   -56(%rax), %xmm1
    movsd   (%rax), %xmm2
    movsd   56(%rax), %xmm3
    movsd   112(%rax), %xmm4
    # b1
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm0, %xmm8
    subsd   %xmm5, %xmm8
    addsd   %xmm2, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   K1312(%rip), %xmm8
    movapd  %xmm1, %xmm5
    mulsd   K4(%rip), %xmm5
    movapd  %xmm0, %xmm9
    subsd   %xmm5, %xmm9
    movapd  %xmm2, %xmm5
    mulsd   K3(%rip), %xmm5
    addsd   %xmm5, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   K025(%rip), %xmm9
    addsd   %xmm9, %xmm8
    # b2
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm9
    subsd   %xmm5, %xmm9
    addsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   K1312(%rip), %xmm9
    movapd  %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   K025(%rip), %xmm5
    addsd   %xmm5, %xmm9
    # b3
    movapd  %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm10
    subsd   %xmm5, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   K1312(%rip), %xmm10
    movapd  %xmm2, %xmm5
    mulsd   K3(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   K4(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   K025(%rip), %xmm5
    addsd   %xmm5, %xmm10
    # tau
    movapd  %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   KABS(%rip), %xmm11
    movapd  %xmm11, %xmm5
    movapd  %xmm8, %xmm6
    addsd   K1e36(%rip), %xmm6
    divsd   %xmm6, %xmm5
    addsd   K1(%rip), %xmm5
    movapd  %xmm11, %xmm6
    movapd  %xmm9, %xmm12
    addsd   K1e36(%rip), %xmm12
    divsd   %xmm12, %xmm6
    addsd   K1(%rip), %xmm6
    movapd  %xmm11, %xmm7
    movapd  %xmm10, %xmm12
    addsd   K1e36(%rip), %xmm12
    divsd   %xmm12, %xmm7
    addsd   K1(%rip), %xmm7
    # right weights
    movsd   K01(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    movsd   K06(%rip), %xmm9
    mulsd   %xmm6, %xmm9
    movsd   K03(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11
    divsd   %xmm11, %xmm8
    divsd   %xmm11, %xmm9
    divsd   %xmm11, %xmm10
    movapd  %xmm0, %xmm13
    mulsd   K2(%rip), %xmm13
    movapd  %xmm1, %xmm14
    mulsd   K7(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movapd  %xmm2, %xmm14
    mulsd   K11(%rip), %xmm14
    addsd   %xmm14, %xmm13
    divsd   K6(%rip), %xmm13
    mulsd   %xmm8, %xmm13
    movapd  %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   K5(%rip), %xmm13
    subsd   %xmm1, %xmm13
    movapd  %xmm3, %xmm14
    mulsd   K2(%rip), %xmm14
    addsd   %xmm14, %xmm13
    divsd   K6(%rip), %xmm13
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   K2(%rip), %xmm13
    movapd  %xmm3, %xmm14
    mulsd   K5(%rip), %xmm14
    addsd   %xmm14, %xmm13
    subsd   %xmm4, %xmm13
    divsd   K6(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm13, %xmm12
    # left weights
    movsd   K03(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    movsd   K06(%rip), %xmm9
    mulsd   %xmm6, %xmm9
    movsd   K01(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11
    divsd   %xmm11, %xmm8
    divsd   %xmm11, %xmm9
    divsd   %xmm11, %xmm10
    movapd  %xmm1, %xmm13
    mulsd   K5(%rip), %xmm13
    subsd   %xmm0, %xmm13
    movapd  %xmm2, %xmm14
    mulsd   K2(%rip), %xmm14
    addsd   %xmm14, %xmm13
    divsd   K6(%rip), %xmm13
    mulsd   %xmm8, %xmm13
    movapd  %xmm1, %xmm14
    mulsd   K2(%rip), %xmm14
    movapd  %xmm2, %xmm11
    mulsd   K5(%rip), %xmm11
    addsd   %xmm11, %xmm14
    subsd   %xmm3, %xmm14
    divsd   K6(%rip), %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm2, %xmm14
    mulsd   K11(%rip), %xmm14
    movapd  %xmm3, %xmm11
    mulsd   K7(%rip), %xmm11
    subsd   %xmm11, %xmm14
    movapd  %xmm4, %xmm11
    mulsd   K2(%rip), %xmm11
    addsd   %xmm11, %xmm14
    divsd   K6(%rip), %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm13
    # flatten blend
    movsd   K1(%rip), %xmm14
    subsd   %xmm15, %xmm14
    mulsd   %xmm2, %xmm14
    mulsd   %xmm15, %xmm13
    addsd   %xmm14, %xmm13
    mulsd   %xmm15, %xmm12
    addsd   %xmm14, %xmm12
    # monotonicity check
    movapd  %xmm12, %xmm5
    subsd   %xmm2, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm13, %xmm6
    mulsd   %xmm6, %xmm5
    xorpd   %xmm6, %xmm6
    cmplesd %xmm6, %xmm5
    movapd  %xmm5, %xmm7
    andnpd  %xmm13, %xmm7
    movapd  %xmm5, %xmm8
    andpd   %xmm2, %xmm8
    orpd    %xmm8, %xmm7
    andnpd  %xmm12, %xmm5
    orpd    %xmm8, %xmm5
    movsd   %xmm7, (%rdx)
    movsd   %xmm5, (%rcx)
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rcx
    cmpq    %r9, %rax
    jb      2b
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .balign 16
KABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
K1:     .double 1.0
K2:     .double 2.0
K3:     .double 3.0
K4:     .double 4.0
K5:     .double 5.0
K6:     .double 6.0
K7:     .double 7.0
K11:    .double 11.0
K05:    .double 0.5
K025:   .double 0.25
K075:   .double 0.75
K085:   .double 0.85
K010:   .double 0.10
K01:    .double 0.1
K03:    .double 0.3
K06:    .double 0.6
K1e99:  .double 1e-99
K1e36:  .double 1e-36
K1312:  .quad 0x3FF1555555555555

    .section .note.GNU-stack,"",@progbits
