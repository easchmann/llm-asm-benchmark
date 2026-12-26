# ni_faceflux - x86-64 SysV, GNU as, AT&T syntax
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)

        .text

# Compute conserved U and physical flux F for a face state stored at s(%rsp)
.macro UF s, U, F
        movsd   \s+0(%rsp), %xmm0
        movsd   \s+8(%rsp), %xmm1
        movsd   \s+16(%rsp), %xmm2
        movsd   \s+24(%rsp), %xmm3
        movsd   %xmm0, \U+0(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, \U+8(%rsp)
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, \U+16(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \U+24(%rsp)
        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .LHALF(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   %xmm8, %xmm7
        addsd   \s+48(%rsp), %xmm7
        movsd   %xmm7, \U+32(%rsp)
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, \F+0(%rsp)
        mulsd   %xmm1, %xmm4
        addsd   \s+32(%rsp), %xmm4
        movsd   %xmm4, \F+8(%rsp)
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, \F+16(%rsp)
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \F+24(%rsp)
        addsd   \s+32(%rsp), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, \F+32(%rsp)
.endm

# Conserved variables of a q cell at b(%r12)
.macro CONS b, r0, r1, r2, r3, r4, t1, t2
        movsd   \b(%r12), \r0
        movsd   \b+8(%r12), \t1
        movapd  \t1, \r1
        mulsd   \r0, \r1
        mulsd   \t1, \t1
        movsd   \b+16(%r12), \t2
        movapd  \t2, \r2
        mulsd   \r0, \r2
        mulsd   \t2, \t2
        addsd   \t2, \t1
        movsd   \b+24(%r12), \t2
        movapd  \t2, \r3
        mulsd   \r0, \r3
        mulsd   \t2, \t2
        addsd   \t2, \t1
        movsd   .LHALF(%rip), \r4
        mulsd   \r0, \r4
        mulsd   \t1, \r4
        addsd   \b+48(%r12), \r4
.endm

.macro FUPD a, b, off
        subsd   \b, \a
        mulsd   %xmm12, \a
        addsd   \off(%rbp), \a
        movsd   \a, \off(%rbp)
.endm

.macro HLLCF u, off
        subsd   \off(%r11), \u
        mulsd   %xmm5, \u
        addsd   \off(%rax), \u
        movsd   \u, \off(%rbp)
.endm

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $520, %rsp

        movsd   %xmm0, 0(%rsp)          # tiny
        movsd   %xmm1, 8(%rsp)          # smalldens
        movsd   %xmm2, 16(%rsp)         # smallpres
        movsd   %xmm3, 24(%rsp)         # cvisc
        movq    %rdi, %r13              # n
        movq    %rdx, %r14              # shock
        movq    %rcx, %r15              # hybrid
        movq    %r8, %rbp               # flux (face 0)
        leaq    112(%rsi), %r12         # cell -1
        movq    $-1, %rbx

.Lcell:
        # ---------- flattening ----------
        movsd   -24(%r12), %xmm0
        movsd   88(%r12), %xmm1
        subsd   %xmm0, %xmm1
        andpd   .LABSMASK(%rip), %xmm1          # d1
        movsd   144(%r12), %xmm2
        subsd   -80(%r12), %xmm2
        andpd   .LABSMASK(%rip), %xmm2          # d2
        maxsd   .LC99(%rip), %xmm2
        movapd  %xmm1, %xmm3
        divsd   %xmm2, %xmm3                    # b
        movsd   40(%r12), %xmm4
        mulsd   32(%r12), %xmm4
        movapd  %xmm1, %xmm5
        divsd   %xmm4, %xmm5                    # z
        movsd   .LC085(%rip), %xmm6
        subsd   %xmm3, %xmm6
        divsd   .LC010(%rip), %xmm6
        minsd   .LONE(%rip), %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm6                    # a
        movsd   .LONE(%rip), %xmm8              # g
        movsd   8(%r12), %xmm9
        ucomisd 64(%r12), %xmm9
        jbe     .Lnog
        movsd   .LC075(%rip), %xmm8
        subsd   %xmm5, %xmm8
        divsd   .LHALF(%rip), %xmm8
        minsd   .LONE(%rip), %xmm8
        maxsd   %xmm6, %xmm8
.Lnog:
        minsd   .LONE(%rip), %xmm8
        movsd   %xmm8, 32(%rsp)

        # ---------- reconstruction ----------
        xorl    %ecx, %ecx
.Lk:
        movsd   -112(%r12,%rcx), %xmm0
        movsd   -56(%r12,%rcx), %xmm1
        movsd   (%r12,%rcx), %xmm2
        movsd   56(%r12,%rcx), %xmm3
        movsd   112(%r12,%rcx), %xmm4
        # b1
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC1312(%rip), %xmm8
        movapd  %xmm1, %xmm5
        mulsd   .LC4(%rip), %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        movapd  %xmm2, %xmm5
        mulsd   .LC3(%rip), %xmm5
        addsd   %xmm5, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LQ025(%rip), %xmm6
        addsd   %xmm6, %xmm8
        # b2
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm9
        subsd   %xmm5, %xmm9
        addsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC1312(%rip), %xmm9
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LQ025(%rip), %xmm6
        addsd   %xmm6, %xmm9
        # b3
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        movapd  %xmm2, %xmm10
        subsd   %xmm5, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .LC1312(%rip), %xmm10
        movapd  %xmm2, %xmm6
        mulsd   .LC3(%rip), %xmm6
        movapd  %xmm3, %xmm5
        mulsd   .LC4(%rip), %xmm5
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LQ025(%rip), %xmm6
        addsd   %xmm6, %xmm10
        # tau
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .LABSMASK(%rip), %xmm11
        # c1..c3
        addsd   .LEPS(%rip), %xmm8
        movapd  %xmm11, %xmm5
        divsd   %xmm8, %xmm5
        addsd   .LONE(%rip), %xmm5
        movapd  %xmm5, %xmm8
        addsd   .LEPS(%rip), %xmm9
        movapd  %xmm11, %xmm5
        divsd   %xmm9, %xmm5
        addsd   .LONE(%rip), %xmm5
        movapd  %xmm5, %xmm9
        addsd   .LEPS(%rip), %xmm10
        movapd  %xmm11, %xmm5
        divsd   %xmm10, %xmm5
        addsd   .LONE(%rip), %xmm5
        movapd  %xmm5, %xmm10
        # right weights
        movsd   .LW01(%rip), %xmm11
        mulsd   %xmm8, %xmm11
        movsd   .LW06(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        movsd   .LW03(%rip), %xmm13
        mulsd   %xmm10, %xmm13
        movapd  %xmm11, %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm13, %xmm14
        divsd   %xmm14, %xmm11
        divsd   %xmm14, %xmm12
        divsd   %xmm14, %xmm13
        # R1
        movapd  %xmm0, %xmm5
        addsd   %xmm0, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   .LC7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .LC11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   .LC6(%rip), %xmm5
        mulsd   %xmm11, %xmm5
        # R2
        movapd  %xmm2, %xmm6
        mulsd   .LC5(%rip), %xmm6
        subsd   %xmm1, %xmm6
        movapd  %xmm3, %xmm7
        addsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        divsd   .LC6(%rip), %xmm6
        mulsd   %xmm12, %xmm6
        addsd   %xmm6, %xmm5
        # R3
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   .LC5(%rip), %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm4, %xmm6
        divsd   .LC6(%rip), %xmm6
        mulsd   %xmm13, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm5, %xmm14                   # r
        # left weights
        movsd   .LW03(%rip), %xmm11
        mulsd   %xmm8, %xmm11
        movsd   .LW06(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        movsd   .LW01(%rip), %xmm13
        mulsd   %xmm10, %xmm13
        movapd  %xmm11, %xmm7
        addsd   %xmm12, %xmm7
        addsd   %xmm13, %xmm7
        divsd   %xmm7, %xmm11
        divsd   %xmm7, %xmm12
        divsd   %xmm7, %xmm13
        # L1
        movapd  %xmm1, %xmm5
        mulsd   .LC5(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .LC6(%rip), %xmm5
        mulsd   %xmm11, %xmm5
        # L2
        movapd  %xmm1, %xmm6
        addsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   .LC5(%rip), %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm3, %xmm6
        divsd   .LC6(%rip), %xmm6
        mulsd   %xmm12, %xmm6
        addsd   %xmm6, %xmm5
        # L3
        movapd  %xmm2, %xmm6
        mulsd   .LC11(%rip), %xmm6
        movapd  %xmm3, %xmm7
        mulsd   .LC7(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm4, %xmm7
        addsd   %xmm4, %xmm7
        addsd   %xmm7, %xmm6
        divsd   .LC6(%rip), %xmm6
        mulsd   %xmm13, %xmm6
        addsd   %xmm6, %xmm5                    # l
        # flattening blend
        movsd   32(%rsp), %xmm15
        movsd   .LONE(%rip), %xmm13
        subsd   %xmm15, %xmm13
        movapd  %xmm13, %xmm12
        mulsd   %xmm2, %xmm12
        mulsd   %xmm15, %xmm5
        addsd   %xmm12, %xmm5
        mulsd   %xmm15, %xmm14
        addsd   %xmm12, %xmm14
        # monotonicity check
        movapd  %xmm14, %xmm6
        subsd   %xmm2, %xmm6
        movapd  %xmm2, %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm6
        xorpd   %xmm7, %xmm7
        ucomisd %xmm6, %xmm7
        jb      .Lkeep
        movapd  %xmm2, %xmm5
        movapd  %xmm2, %xmm14
.Lkeep:
        movsd   %xmm5, 64(%rsp,%rcx)
        movsd   %xmm14, 128(%rsp,%rcx)
        addq    $8, %rcx
        cmpq    $56, %rcx
        jne     .Lk

        # clamps
        movsd   64(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)
        movsd   96(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 96(%rsp)
        movsd   128(%rsp), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
        movsd   160(%rsp), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)

        testq   %rbx, %rbx
        js      .Lskipface

        # ---------- Riemann flux, face f = rbx ----------
        movsd   192(%rsp), %xmm0
        minsd   64(%rsp), %xmm0
        minsd   224(%rsp), %xmm0
        minsd   96(%rsp), %xmm0
        movsd   0(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        ja      .Lzero

        UF      192, 256, 336
        UF      64, 296, 376

        movsd   232(%rsp), %xmm0
        mulsd   224(%rsp), %xmm0
        divsd   192(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0                    # cL
        movsd   104(%rsp), %xmm1
        mulsd   96(%rsp), %xmm1
        divsd   64(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1                    # cR
        movsd   200(%rsp), %xmm14
        subsd   %xmm0, %xmm14
        movsd   72(%rsp), %xmm2
        subsd   %xmm1, %xmm2
        minsd   %xmm2, %xmm14                   # SL
        movsd   200(%rsp), %xmm15
        addsd   %xmm0, %xmm15
        movsd   72(%rsp), %xmm2
        addsd   %xmm1, %xmm2
        maxsd   %xmm2, %xmm15                   # SR
        xorpd   %xmm11, %xmm11

        testq   %r15, %r15
        jz      .Lhllc
        cmpq    $0, (%r14,%rbx,8)
        jne     .Lhll
        cmpq    $0, 8(%r14,%rbx,8)
        je      .Lhllc
.Lhll:
        ucomisd %xmm11, %xmm14
        ja      .LuseFL
        ucomisd %xmm15, %xmm11
        ja      .LuseFR
        movapd  %xmm15, %xmm12
        mulsd   %xmm14, %xmm12                  # SR*SL
        movapd  %xmm15, %xmm13
        subsd   %xmm14, %xmm13                  # SR-SL
        xorl    %eax, %eax
.Lhllv:
        movsd   336(%rsp,%rax), %xmm0
        mulsd   %xmm15, %xmm0
        movsd   376(%rsp,%rax), %xmm1
        mulsd   %xmm14, %xmm1
        subsd   %xmm1, %xmm0
        movsd   296(%rsp,%rax), %xmm2
        subsd   256(%rsp,%rax), %xmm2
        mulsd   %xmm12, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, (%rbp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhllv
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm11, %xmm14
        jae     .LuseFL
        ucomisd %xmm15, %xmm11
        ja      .LuseFR
        movapd  %xmm14, %xmm0
        subsd   200(%rsp), %xmm0
        mulsd   192(%rsp), %xmm0                # lm
        movapd  %xmm15, %xmm1
        subsd   72(%rsp), %xmm1
        mulsd   64(%rsp), %xmm1                 # rm
        movapd  %xmm1, %xmm2
        mulsd   72(%rsp), %xmm2
        movapd  %xmm0, %xmm3
        mulsd   200(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        addsd   224(%rsp), %xmm2
        subsd   96(%rsp), %xmm2
        movapd  %xmm1, %xmm4
        subsd   %xmm0, %xmm4
        divsd   %xmm4, %xmm2                    # qs
        movapd  %xmm2, %xmm3
        subsd   200(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   224(%rsp), %xmm3                # ps
        ucomisd %xmm11, %xmm2
        jae     .LKL
        leaq    64(%rsp), %r10
        leaq    296(%rsp), %r11
        leaq    376(%rsp), %rax
        movapd  %xmm15, %xmm5
        jmp     .LKdone
.LKL:
        leaq    192(%rsp), %r10
        leaq    256(%rsp), %r11
        leaq    336(%rsp), %rax
        movapd  %xmm14, %xmm5
.LKdone:
        movapd  %xmm5, %xmm6
        subsd   8(%r10), %xmm6                  # nk
        movapd  %xmm5, %xmm7
        subsd   %xmm2, %xmm7                    # dk
        movsd   (%r10), %xmm8
        mulsd   %xmm6, %xmm8
        divsd   %xmm7, %xmm8                    # Us0
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9                    # Us1
        movsd   16(%r11), %xmm10
        mulsd   %xmm6, %xmm10
        divsd   %xmm7, %xmm10                   # Us2
        movsd   24(%r11), %xmm12
        mulsd   %xmm6, %xmm12
        divsd   %xmm7, %xmm12                   # Us3
        movsd   32(%r11), %xmm13
        mulsd   %xmm6, %xmm13
        movapd  %xmm3, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   %xmm0, %xmm13
        movsd   32(%r10), %xmm1
        mulsd   8(%r10), %xmm1
        subsd   %xmm1, %xmm13
        divsd   %xmm7, %xmm13                   # Us4
        HLLCF   %xmm8, 0
        HLLCF   %xmm9, 8
        HLLCF   %xmm10, 16
        HLLCF   %xmm12, 24
        HLLCF   %xmm13, 32
        jmp     .Lvisc

.LuseFL:
        leaq    336(%rsp), %rax
        jmp     .Lcopy
.LuseFR:
        leaq    376(%rsp), %rax
.Lcopy:
        movsd   0(%rax), %xmm0
        movsd   %xmm0, 0(%rbp)
        movsd   8(%rax), %xmm0
        movsd   %xmm0, 8(%rbp)
        movsd   16(%rax), %xmm0
        movsd   %xmm0, 16(%rbp)
        movsd   24(%rax), %xmm0
        movsd   %xmm0, 24(%rbp)
        movsd   32(%rax), %xmm0
        movsd   %xmm0, 32(%rbp)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rbp)
        movsd   %xmm0, 8(%rbp)
        movsd   %xmm0, 16(%rbp)
        movsd   %xmm0, 24(%rbp)
        movsd   %xmm0, 32(%rbp)

.Lvisc:
        movsd   24(%rsp), %xmm12
        xorpd   %xmm13, %xmm13
        ucomisd %xmm13, %xmm12
        jne     .Ldov
        jp      .Ldov
        jmp     .Lnov
.Ldov:
        movsd   -48(%r12), %xmm0
        subsd   8(%r12), %xmm0
        maxsd   %xmm13, %xmm0
        mulsd   %xmm0, %xmm12                   # nu
        CONS    -56, %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm10, %xmm11
        CONS    0, %xmm5, %xmm6, %xmm7, %xmm8, %xmm9, %xmm10, %xmm11
        FUPD    %xmm0, %xmm5, 0
        FUPD    %xmm1, %xmm6, 8
        FUPD    %xmm2, %xmm7, 16
        FUPD    %xmm3, %xmm8, 24
        FUPD    %xmm4, %xmm9, 32
.Lnov:
        addq    $40, %rbp

.Lskipface:
        # prevR <- curR
        movsd   128(%rsp), %xmm0
        movsd   %xmm0, 192(%rsp)
        movsd   136(%rsp), %xmm0
        movsd   %xmm0, 200(%rsp)
        movsd   144(%rsp), %xmm0
        movsd   %xmm0, 208(%rsp)
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 216(%rsp)
        movsd   160(%rsp), %xmm0
        movsd   %xmm0, 224(%rsp)
        movsd   168(%rsp), %xmm0
        movsd   %xmm0, 232(%rsp)
        movsd   176(%rsp), %xmm0
        movsd   %xmm0, 240(%rsp)

        addq    $56, %r12
        incq    %rbx
        cmpq    %r13, %rbx
        jle     .Lcell

        addq    $520, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align 16
.LABSMASK:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
.LONE:   .double 1.0
.LHALF:  .double 0.5
.LQ025:  .double 0.25
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC5:    .double 5.0
.LC6:    .double 6.0
.LC7:    .double 7.0
.LC11:   .double 11.0
.LC1312: .double 1.0833333333333333
.LEPS:   .double 1e-36
.LC99:   .double 1e-99
.LW01:   .double 0.1
.LW03:   .double 0.3
.LW06:   .double 0.6
.LC085:  .double 0.85
.LC010:  .double 0.10
.LC075:  .double 0.75

        .section .note.GNU-stack,"",@progbits
