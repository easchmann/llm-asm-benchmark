# spark_faceflux - x86-64 SysV, GNU as (AT&T syntax)
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)

        .section .rodata
        .align 16
.LABSM:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGNM: .quad 0x8000000000000000, 0x8000000000000000
        .align 8
.LC0:    .double 0.0
.LC1:    .double 1.0
.LC2:    .double 2.0
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC5:    .double 5.0
.LC6:    .double 6.0
.LC7:    .double 7.0
.LC11:   .double 11.0
.LC12:   .double 12.0
.LC13:   .double 13.0
.LC025:  .double 0.25
.LC05:   .double 0.5
.LC01:   .double 0.1
.LC03:   .double 0.3
.LC06:   .double 0.6
.LC075:  .double 0.75
.LC085:  .double 0.85
.LC1EM99: .double 1e-99
.LCEPS:  .double 1e-36

# ---------------------------------------------------------------- macros
.macro TINYCHK off
        movsd   \off(%rsp), %xmm0
        comisd  .LC0(%rip), %xmm0
        jbe     1f
        comisd  %xmm7, %xmm0
        jb      .Lzero
1:
.endm

# compute U and F for a state at \base(%rsp) -> U at \uo, F at \fo
.macro SIDE base, uo, fo
        movsd   \base(%rsp), %xmm0
        movsd   \base+8(%rsp), %xmm1
        movsd   \base+16(%rsp), %xmm2
        movsd   \base+24(%rsp), %xmm3
        movsd   \base+32(%rsp), %xmm4
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        movsd   .LC05(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   \base+48(%rsp), %xmm7
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movapd  %xmm0, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm0, \uo(%rsp)
        movsd   %xmm8, \uo+8(%rsp)
        movsd   %xmm9, \uo+16(%rsp)
        movsd   %xmm10, \uo+24(%rsp)
        movsd   %xmm7, \uo+32(%rsp)
        movsd   %xmm8, \fo(%rsp)
        movapd  %xmm8, %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm4, %xmm11
        movsd   %xmm11, \fo+8(%rsp)
        movapd  %xmm8, %xmm11
        mulsd   %xmm2, %xmm11
        movsd   %xmm11, \fo+16(%rsp)
        movapd  %xmm8, %xmm11
        mulsd   %xmm3, %xmm11
        movsd   %xmm11, \fo+24(%rsp)
        movapd  %xmm7, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm1, %xmm11
        movsd   %xmm11, \fo+32(%rsp)
.endm

.macro STARF reg, idx
        subsd   \idx*8(%rcx), \reg
        mulsd   %xmm12, \reg
        addsd   \idx*8(%rdx), \reg
        movsd   \reg, 448+\idx*8(%rsp)
.endm

.macro CONS p, a, b, c, d, e
        movsd   0(\p), \a
        movapd  \a, \b
        mulsd   8(\p), \b
        movapd  \a, \c
        mulsd   16(\p), \c
        movapd  \a, \d
        mulsd   24(\p), \d
        movsd   8(\p), %xmm11
        mulsd   %xmm11, %xmm11
        movsd   16(\p), %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm11
        movsd   24(\p), %xmm12
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .LC05(%rip), \e
        mulsd   \a, \e
        mulsd   %xmm11, \e
        addsd   48(\p), \e
.endm

.macro VOUT a, b, idx
        subsd   \b, \a
        mulsd   %xmm0, \a
        addsd   448+\idx*8(%rsp), \a
        movsd   \a, \idx*8(%rbx)
.endm

# ---------------------------------------------------------------- code
        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $520, %rsp
# stack: 0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 flat,
#        40 (0.85-0.75), 48 13/12, 64 curL[7], 128 curR[7], 192 prevR[7],
#        256 UL, 304 FL, 352 UR, 400 FR, 448 F
        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movsd   .LC085(%rip), %xmm0
        subsd   .LC075(%rip), %xmm0
        movsd   %xmm0, 40(%rsp)
        movsd   .LC13(%rip), %xmm0
        divsd   .LC12(%rip), %xmm0
        movsd   %xmm0, 48(%rsp)
        movq    %rdi, %r12
        leaq    224(%rsi), %r13
        movq    %rdx, %r14
        movq    %rcx, %r15
        movq    %r8, %rbx
        movq    $-1, %rbp

.Lcell:
# ---------------- flattening
        movsd   .LC1(%rip), %xmm7
        leaq    -1(%rbp), %rax
        imulq   $56, %rax, %rdx
        addq    %r13, %rdx
        movl    $3, %ecx
.Lflat:
        movsd   88(%rdx), %xmm0
        subsd   -24(%rdx), %xmm0
        andpd   .LABSM(%rip), %xmm0
        movsd   144(%rdx), %xmm1
        subsd   -80(%rdx), %xmm1
        andpd   .LABSM(%rip), %xmm1
        maxsd   .LC1EM99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   40(%rdx), %xmm3
        mulsd   32(%rdx), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4
        movsd   .LC085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   40(%rsp), %xmm5
        minsd   .LC1(%rip), %xmm5
        maxsd   .LC0(%rip), %xmm5
        movsd   64(%rdx), %xmm6
        comisd  -48(%rdx), %xmm6
        jb      .Lflat_comp
        movsd   .LC1(%rip), %xmm5
        jmp     .Lflat_min
.Lflat_comp:
        movsd   .LC075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   .LC05(%rip), %xmm6
        minsd   .LC1(%rip), %xmm6
        maxsd   %xmm6, %xmm5
.Lflat_min:
        minsd   %xmm5, %xmm7
        addq    $56, %rdx
        decl    %ecx
        jnz     .Lflat
        movsd   %xmm7, 32(%rsp)

# ---------------- WENO reconstruction
        leaq    -2(%rbp), %rax
        imulq   $56, %rax, %rdx
        addq    %r13, %rdx
        xorl    %ecx, %ecx
.Lweno:
        movsd   0(%rdx), %xmm8
        movsd   56(%rdx), %xmm9
        movsd   112(%rdx), %xmm10
        movsd   168(%rdx), %xmm11
        movsd   224(%rdx), %xmm12
        # b1
        movapd  %xmm9, %xmm0
        mulsd   .LC2(%rip), %xmm0
        movapd  %xmm8, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm10, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   48(%rsp), %xmm1
        movapd  %xmm9, %xmm0
        mulsd   .LC4(%rip), %xmm0
        movapd  %xmm8, %xmm2
        subsd   %xmm0, %xmm2
        movapd  %xmm10, %xmm0
        mulsd   .LC3(%rip), %xmm0
        addsd   %xmm0, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .LC025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movapd  %xmm1, %xmm13
        # b2
        movapd  %xmm10, %xmm0
        mulsd   .LC2(%rip), %xmm0
        movapd  %xmm9, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm11, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   48(%rsp), %xmm1
        movapd  %xmm9, %xmm2
        subsd   %xmm11, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .LC025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movapd  %xmm1, %xmm14
        # b3
        movapd  %xmm11, %xmm0
        mulsd   .LC2(%rip), %xmm0
        movapd  %xmm10, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm12, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   48(%rsp), %xmm1
        movapd  %xmm10, %xmm2
        mulsd   .LC3(%rip), %xmm2
        movapd  %xmm11, %xmm0
        mulsd   .LC4(%rip), %xmm0
        subsd   %xmm0, %xmm2
        addsd   %xmm12, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .LC025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movapd  %xmm1, %xmm15
        # tau
        movapd  %xmm13, %xmm0
        subsd   %xmm15, %xmm0
        andpd   .LABSM(%rip), %xmm0
        # c1, c2, c3
        addsd   .LCEPS(%rip), %xmm13
        movapd  %xmm0, %xmm1
        divsd   %xmm13, %xmm1
        addsd   .LC1(%rip), %xmm1
        addsd   .LCEPS(%rip), %xmm14
        movapd  %xmm0, %xmm2
        divsd   %xmm14, %xmm2
        addsd   .LC1(%rip), %xmm2
        addsd   .LCEPS(%rip), %xmm15
        movapd  %xmm0, %xmm3
        divsd   %xmm15, %xmm3
        addsd   .LC1(%rip), %xmm3
        # right weights
        movapd  %xmm1, %xmm4
        mulsd   .LC01(%rip), %xmm4
        movapd  %xmm2, %xmm5
        mulsd   .LC06(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .LC03(%rip), %xmm6
        movapd  %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7
        divsd   %xmm7, %xmm4
        divsd   %xmm7, %xmm5
        divsd   %xmm7, %xmm6
        # r
        movapd  %xmm8, %xmm13
        mulsd   .LC2(%rip), %xmm13
        movapd  %xmm9, %xmm14
        mulsd   .LC7(%rip), %xmm14
        subsd   %xmm14, %xmm13
        movapd  %xmm10, %xmm14
        mulsd   .LC11(%rip), %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm4, %xmm13
        divsd   .LC6(%rip), %xmm13
        movapd  %xmm10, %xmm14
        mulsd   .LC5(%rip), %xmm14
        subsd   %xmm9, %xmm14
        movapd  %xmm11, %xmm15
        mulsd   .LC2(%rip), %xmm15
        addsd   %xmm15, %xmm14
        mulsd   %xmm5, %xmm14
        divsd   .LC6(%rip), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm10, %xmm14
        mulsd   .LC2(%rip), %xmm14
        movapd  %xmm11, %xmm15
        mulsd   .LC5(%rip), %xmm15
        addsd   %xmm15, %xmm14
        subsd   %xmm12, %xmm14
        mulsd   %xmm6, %xmm14
        divsd   .LC6(%rip), %xmm14
        addsd   %xmm14, %xmm13
        # left weights
        movapd  %xmm1, %xmm4
        mulsd   .LC03(%rip), %xmm4
        movapd  %xmm2, %xmm5
        mulsd   .LC06(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .LC01(%rip), %xmm6
        movapd  %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7
        divsd   %xmm7, %xmm4
        divsd   %xmm7, %xmm5
        divsd   %xmm7, %xmm6
        # l
        movapd  %xmm9, %xmm0
        mulsd   .LC5(%rip), %xmm0
        subsd   %xmm8, %xmm0
        movapd  %xmm10, %xmm1
        mulsd   .LC2(%rip), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm4, %xmm0
        divsd   .LC6(%rip), %xmm0
        movapd  %xmm9, %xmm1
        mulsd   .LC2(%rip), %xmm1
        movapd  %xmm10, %xmm2
        mulsd   .LC5(%rip), %xmm2
        addsd   %xmm2, %xmm1
        subsd   %xmm11, %xmm1
        mulsd   %xmm5, %xmm1
        divsd   .LC6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm10, %xmm1
        mulsd   .LC11(%rip), %xmm1
        movapd  %xmm11, %xmm2
        mulsd   .LC7(%rip), %xmm2
        subsd   %xmm2, %xmm1
        movapd  %xmm12, %xmm2
        mulsd   .LC2(%rip), %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm6, %xmm1
        divsd   .LC6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        # flattening blend
        movsd   32(%rsp), %xmm15
        movsd   .LC1(%rip), %xmm1
        subsd   %xmm15, %xmm1
        movapd  %xmm10, %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   %xmm15, %xmm13
        addsd   %xmm2, %xmm13
        mulsd   %xmm15, %xmm0
        addsd   %xmm2, %xmm0
        # monotonicity check
        movapd  %xmm13, %xmm3
        subsd   %xmm10, %xmm3
        movapd  %xmm10, %xmm4
        subsd   %xmm0, %xmm4
        mulsd   %xmm4, %xmm3
        comisd  .LC0(%rip), %xmm3
        jp      .Lwstore
        ja      .Lwstore
        movapd  %xmm10, %xmm13
        movapd  %xmm10, %xmm0
.Lwstore:
        movsd   %xmm13, 128(%rsp,%rcx,8)
        movsd   %xmm0, 64(%rsp,%rcx,8)
        addq    $8, %rdx
        incq    %rcx
        cmpq    $7, %rcx
        jne     .Lweno

        # floors
        movsd   8(%rsp), %xmm0
        movsd   64(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 64(%rsp)
        movsd   128(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 128(%rsp)
        movsd   16(%rsp), %xmm0
        movsd   96(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 96(%rsp)
        movsd   160(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 160(%rsp)

        testq   %rbp, %rbp
        js      .Lcopy

# ---------------- Riemann flux at face f = rbp; L = prevR(192), R = curL(64)
        movsd   0(%rsp), %xmm7
        TINYCHK 192
        TINYCHK 64
        TINYCHK 224
        TINYCHK 96

        SIDE    192, 256, 304
        SIDE    64, 352, 400

        movsd   232(%rsp), %xmm0
        mulsd   224(%rsp), %xmm0
        divsd   192(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   104(%rsp), %xmm1
        mulsd   96(%rsp), %xmm1
        divsd   64(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   200(%rsp), %xmm8
        subsd   %xmm0, %xmm8
        movsd   72(%rsp), %xmm2
        subsd   %xmm1, %xmm2
        minsd   %xmm2, %xmm8            # SL
        movsd   200(%rsp), %xmm9
        addsd   %xmm0, %xmm9
        movsd   72(%rsp), %xmm2
        addsd   %xmm1, %xmm2
        maxsd   %xmm2, %xmm9            # SR

        testq   %r15, %r15
        jz      .Lhllc
        cmpq    $0, (%r14,%rbp,8)
        jne     .Lhll
        cmpq    $0, 8(%r14,%rbp,8)
        je      .Lhllc
.Lhll:
        comisd  .LC0(%rip), %xmm8
        ja      .LuseFL
        comisd  .LC0(%rip), %xmm9
        jb      .LuseFR
        movapd  %xmm9, %xmm10
        subsd   %xmm8, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm8, %xmm11
        xorl    %eax, %eax
1:
        movsd   304(%rsp,%rax,8), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   400(%rsp,%rax,8), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   352(%rsp,%rax,8), %xmm1
        subsd   256(%rsp,%rax,8), %xmm1
        mulsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, 448(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jne     1b
        jmp     .Lvisc

.Lhllc:
        comisd  .LC0(%rip), %xmm8
        jae     .LuseFL
        movapd  %xmm9, %xmm0
        subsd   72(%rsp), %xmm0         # SR-uR
        movsd   64(%rsp), %xmm1
        mulsd   %xmm0, %xmm1            # rR*(SR-uR)
        movapd  %xmm8, %xmm2
        subsd   200(%rsp), %xmm2        # SL-uL
        movsd   192(%rsp), %xmm3
        mulsd   %xmm2, %xmm3            # rL*(SL-uL)
        movsd   64(%rsp), %xmm4
        mulsd   72(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        movsd   192(%rsp), %xmm5
        mulsd   200(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm5, %xmm4
        addsd   224(%rsp), %xmm4
        subsd   96(%rsp), %xmm4
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        divsd   %xmm6, %xmm4
        movapd  %xmm4, %xmm10           # qs
        movapd  %xmm10, %xmm11
        subsd   200(%rsp), %xmm11
        mulsd   %xmm3, %xmm11
        addsd   224(%rsp), %xmm11       # ps
        comisd  .LC0(%rip), %xmm10
        jae     .LkL
        comisd  .LC0(%rip), %xmm9
        jae     .LkR
        jmp     .LuseFR
.LkL:
        leaq    192(%rsp), %rax
        leaq    256(%rsp), %rcx
        leaq    304(%rsp), %rdx
        movapd  %xmm8, %xmm12
        jmp     .Lstar
.LkR:
        leaq    64(%rsp), %rax
        leaq    352(%rsp), %rcx
        leaq    400(%rsp), %rdx
        movapd  %xmm9, %xmm12
.Lstar:
        movapd  %xmm12, %xmm13
        subsd   %xmm10, %xmm13          # d
        movapd  %xmm12, %xmm0
        subsd   8(%rax), %xmm0          # S-uK
        movsd   0(%rax), %xmm1
        mulsd   %xmm0, %xmm1
        divsd   %xmm13, %xmm1
        movapd  %xmm1, %xmm2
        mulsd   %xmm10, %xmm2
        movsd   0(%rax), %xmm3
        mulsd   16(%rax), %xmm3
        mulsd   %xmm0, %xmm3
        divsd   %xmm13, %xmm3
        movsd   0(%rax), %xmm4
        mulsd   24(%rax), %xmm4
        mulsd   %xmm0, %xmm4
        divsd   %xmm13, %xmm4
        movsd   32(%rcx), %xmm5
        mulsd   %xmm0, %xmm5
        divsd   %xmm13, %xmm5
        movapd  %xmm11, %xmm6
        mulsd   %xmm10, %xmm6
        movsd   32(%rax), %xmm7
        mulsd   8(%rax), %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm13, %xmm6
        addsd   %xmm6, %xmm5
        STARF   %xmm1, 0
        STARF   %xmm2, 1
        STARF   %xmm3, 2
        STARF   %xmm4, 3
        STARF   %xmm5, 4
        jmp     .Lvisc

.LuseFL:
        movupd  304(%rsp), %xmm0
        movupd  %xmm0, 448(%rsp)
        movupd  320(%rsp), %xmm0
        movupd  %xmm0, 464(%rsp)
        movsd   336(%rsp), %xmm0
        movsd   %xmm0, 480(%rsp)
        jmp     .Lvisc
.LuseFR:
        movupd  400(%rsp), %xmm0
        movupd  %xmm0, 448(%rsp)
        movupd  416(%rsp), %xmm0
        movupd  %xmm0, 464(%rsp)
        movsd   432(%rsp), %xmm0
        movsd   %xmm0, 480(%rsp)
        jmp     .Lvisc
.Lzero:
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 448(%rsp)
        movupd  %xmm0, 464(%rsp)
        movsd   %xmm0, 480(%rsp)

# ---------------- artificial viscosity
.Lvisc:
        imulq   $56, %rbp, %rax
        addq    %r13, %rax              # B = cell f
        leaq    -56(%rax), %rdx         # A = cell f-1
        movsd   8(%rax), %xmm0
        subsd   8(%rdx), %xmm0
        xorpd   .LSIGNM(%rip), %xmm0
        maxsd   .LC0(%rip), %xmm0
        mulsd   24(%rsp), %xmm0         # nu
        CONS    %rdx, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5
        CONS    %rax, %xmm6, %xmm7, %xmm8, %xmm9, %xmm10
        VOUT    %xmm1, %xmm6, 0
        VOUT    %xmm2, %xmm7, 1
        VOUT    %xmm3, %xmm8, 2
        VOUT    %xmm4, %xmm9, 3
        VOUT    %xmm5, %xmm10, 4
        addq    $40, %rbx

.Lcopy:
        movupd  128(%rsp), %xmm0
        movupd  %xmm0, 192(%rsp)
        movupd  144(%rsp), %xmm0
        movupd  %xmm0, 208(%rsp)
        movupd  160(%rsp), %xmm0
        movupd  %xmm0, 224(%rsp)
        movsd   176(%rsp), %xmm0
        movsd   %xmm0, 240(%rsp)

        incq    %rbp
        cmpq    %r12, %rbp
        jle     .Lcell

        addq    $520, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux
        .section .note.GNU-stack,"",@progbits
