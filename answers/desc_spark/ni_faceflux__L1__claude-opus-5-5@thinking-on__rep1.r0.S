# ni_faceflux - x86-64 SysV, GNU as, AT&T syntax
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)

        .set LB,    0          # left state of face  (= right[c-1]) : prim(7) U(5) F(5)
        .set RB,    136        # right state of face (= left[c])    : prim(7) U(5) F(5)
        .set CR,    272        # right[c] (7 doubles)
        .set FLAT,  328
        .set OMF,   336
        .set TINY,  344
        .set SDENS, 352
        .set SPRES, 360
        .set CVISC, 368
        .set SLV,   376
        .set SRV,   384
        .set FRAME, 424

        .section .rodata
        .align 16
.LC_ABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC_ONE:  .double 1.0
.LC_1E99: .double 1e-99
.LC_085:  .double 0.85
.LC_010:  .double 0.10
.LC_075:  .double 0.75
.LC_05:   .double 0.5
.LC_1312: .quad 0x3FF1555555555555
.LC_025:  .double 0.25
.LC_3:    .double 3.0
.LC_4:    .double 4.0
.LC_5:    .double 5.0
.LC_6:    .double 6.0
.LC_7:    .double 7.0
.LC_11:   .double 11.0
.LC_EPS:  .double 1e-36
.LC_01:   .double 0.1
.LC_03:   .double 0.3
.LC_06:   .double 0.6

        .text
        .globl ni_faceflux
        .type ni_faceflux,@function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        movq    %rdi, %rbx              # n
        movq    %rdx, %r14              # shock
        movq    %rcx, %rbp              # hybrid
        movq    %r8, %r15               # flux (current face)
        movsd   %xmm0, TINY(%rsp)
        movsd   %xmm1, SDENS(%rsp)
        movsd   %xmm2, SPRES(%rsp)
        movsd   %xmm3, CVISC(%rsp)
        leaq    112(%rsi), %r12         # cell -1
        movq    $-1, %r13               # c

.Lcell:
        # ---------------- flattening ----------------
        movsd   88(%r12), %xmm0
        subsd   -24(%r12), %xmm0
        andpd   .LC_ABS(%rip), %xmm0            # d1
        movsd   144(%r12), %xmm1
        subsd   -80(%r12), %xmm1
        andpd   .LC_ABS(%rip), %xmm1            # d2
        maxsd   .LC_1E99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    # b
        movsd   40(%r12), %xmm3
        mulsd   32(%r12), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                    # z
        movsd   .LC_085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   .LC_010(%rip), %xmm5
        minsd   .LC_ONE(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5                    # a
        movsd   .LC_ONE(%rip), %xmm7            # g
        movsd   8(%r12), %xmm8
        ucomisd 64(%r12), %xmm8                 # u[c] > u[c+1] ?
        jbe     1f
        movsd   .LC_075(%rip), %xmm9
        subsd   %xmm4, %xmm9
        divsd   .LC_05(%rip), %xmm9
        minsd   .LC_ONE(%rip), %xmm9
        maxsd   %xmm5, %xmm9
        movapd  %xmm9, %xmm7
1:
        minsd   .LC_ONE(%rip), %xmm7
        movsd   %xmm7, FLAT(%rsp)
        movsd   .LC_ONE(%rip), %xmm8
        subsd   %xmm7, %xmm8
        movsd   %xmm8, OMF(%rsp)

        # ---------------- reconstruction ----------------
        xorl    %eax, %eax
.Lk:
        leaq    (%r12,%rax), %r9
        movsd   -112(%r9), %xmm0
        movsd   -56(%r9), %xmm1
        movsd   (%r9), %xmm2
        movsd   56(%r9), %xmm3
        movsd   112(%r9), %xmm4

        # b1
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_1312(%rip), %xmm6
        movapd  %xmm1, %xmm7
        mulsd   .LC_4(%rip), %xmm7
        movapd  %xmm0, %xmm8
        subsd   %xmm7, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   .LC_3(%rip), %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC_025(%rip), %xmm8
        addsd   %xmm8, %xmm6                    # b1
        # b2
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm1, %xmm7
        subsd   %xmm5, %xmm7
        addsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_1312(%rip), %xmm7
        movapd  %xmm1, %xmm8
        subsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC_025(%rip), %xmm8
        addsd   %xmm8, %xmm7                    # b2
        # b3
        movapd  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC_1312(%rip), %xmm8
        movapd  %xmm2, %xmm5
        mulsd   .LC_3(%rip), %xmm5
        movapd  %xmm3, %xmm9
        mulsd   .LC_4(%rip), %xmm9
        subsd   %xmm9, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_025(%rip), %xmm5
        addsd   %xmm5, %xmm8                    # b3
        # tau, c1..c3
        movapd  %xmm6, %xmm5
        subsd   %xmm8, %xmm5
        andpd   .LC_ABS(%rip), %xmm5            # tau
        addsd   .LC_EPS(%rip), %xmm6
        movapd  %xmm5, %xmm9
        divsd   %xmm6, %xmm9
        addsd   .LC_ONE(%rip), %xmm9            # c1
        addsd   .LC_EPS(%rip), %xmm7
        movapd  %xmm5, %xmm10
        divsd   %xmm7, %xmm10
        addsd   .LC_ONE(%rip), %xmm10           # c2
        addsd   .LC_EPS(%rip), %xmm8
        movapd  %xmm5, %xmm11
        divsd   %xmm8, %xmm11
        addsd   .LC_ONE(%rip), %xmm11           # c3
        # R1
        movapd  %xmm0, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   .LC_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .LC_11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   .LC_6(%rip), %xmm5              # R1
        # R2
        movapd  %xmm2, %xmm6
        mulsd   .LC_5(%rip), %xmm6
        subsd   %xmm1, %xmm6
        movapd  %xmm3, %xmm7
        addsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        divsd   .LC_6(%rip), %xmm6              # R2
        # R3
        movapd  %xmm2, %xmm7
        addsd   %xmm7, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   .LC_5(%rip), %xmm8
        addsd   %xmm8, %xmm7
        subsd   %xmm4, %xmm7
        divsd   .LC_6(%rip), %xmm7              # R3
        # right weights
        movapd  %xmm9, %xmm12
        mulsd   .LC_01(%rip), %xmm12
        movapd  %xmm10, %xmm13
        mulsd   .LC_06(%rip), %xmm13
        movapd  %xmm11, %xmm14
        mulsd   .LC_03(%rip), %xmm14
        movapd  %xmm12, %xmm15
        addsd   %xmm13, %xmm15
        addsd   %xmm14, %xmm15
        divsd   %xmm15, %xmm12
        divsd   %xmm15, %xmm13
        divsd   %xmm15, %xmm14
        mulsd   %xmm5, %xmm12
        mulsd   %xmm6, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm7, %xmm14
        addsd   %xmm14, %xmm12                  # r
        # L1
        movapd  %xmm1, %xmm5
        mulsd   .LC_5(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        addsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .LC_6(%rip), %xmm5              # L1
        # L2
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   .LC_5(%rip), %xmm7
        addsd   %xmm7, %xmm6
        subsd   %xmm3, %xmm6
        divsd   .LC_6(%rip), %xmm6              # L2
        # L3
        movapd  %xmm2, %xmm7
        mulsd   .LC_11(%rip), %xmm7
        movapd  %xmm3, %xmm8
        mulsd   .LC_7(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm8
        addsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        divsd   .LC_6(%rip), %xmm7              # L3
        # left weights
        movapd  %xmm9, %xmm13
        mulsd   .LC_03(%rip), %xmm13
        mulsd   .LC_06(%rip), %xmm10
        mulsd   .LC_01(%rip), %xmm11
        movapd  %xmm13, %xmm15
        addsd   %xmm10, %xmm15
        addsd   %xmm11, %xmm15
        divsd   %xmm15, %xmm13
        divsd   %xmm15, %xmm10
        divsd   %xmm15, %xmm11
        mulsd   %xmm5, %xmm13
        mulsd   %xmm6, %xmm10
        addsd   %xmm10, %xmm13
        mulsd   %xmm7, %xmm11
        addsd   %xmm11, %xmm13                  # l
        # flattening blend
        mulsd   FLAT(%rsp), %xmm13
        movapd  %xmm2, %xmm5
        mulsd   OMF(%rsp), %xmm5
        addsd   %xmm5, %xmm13
        mulsd   FLAT(%rsp), %xmm12
        addsd   %xmm5, %xmm12
        # monotonicity
        movapd  %xmm12, %xmm6
        subsd   %xmm2, %xmm6
        movapd  %xmm2, %xmm7
        subsd   %xmm13, %xmm7
        mulsd   %xmm7, %xmm6
        xorpd   %xmm8, %xmm8
        ucomisd %xmm6, %xmm8                    # 0 >= prod ?
        jb      2f
        movapd  %xmm2, %xmm13
        movapd  %xmm2, %xmm12
2:
        movsd   %xmm13, RB(%rsp,%rax)
        movsd   %xmm12, CR(%rsp,%rax)
        addq    $8, %rax
        cmpq    $56, %rax
        jne     .Lk

        # floors
        movsd   RB(%rsp), %xmm0
        maxsd   SDENS(%rsp), %xmm0
        movsd   %xmm0, RB(%rsp)
        movsd   RB+32(%rsp), %xmm0
        maxsd   SPRES(%rsp), %xmm0
        movsd   %xmm0, RB+32(%rsp)
        movsd   CR(%rsp), %xmm0
        maxsd   SDENS(%rsp), %xmm0
        movsd   %xmm0, CR(%rsp)
        movsd   CR+32(%rsp), %xmm0
        maxsd   SPRES(%rsp), %xmm0
        movsd   %xmm0, CR+32(%rsp)

        testq   %r13, %r13
        js      .Lnext

        # ================ face f = c ================
        movsd   TINY(%rsp), %xmm0
        movsd   LB(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   RB(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   LB+32(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero
        movsd   RB+32(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lzero

        leaq    LB(%rsp), %rdi
        movl    $2, %ecx
.Luf:
        movsd   0(%rdi), %xmm0
        movsd   8(%rdi), %xmm1
        movsd   16(%rdi), %xmm2
        movsd   24(%rdi), %xmm3
        movsd   32(%rdi), %xmm4
        movsd   %xmm0, 56(%rdi)
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 64(%rdi)
        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, 72(%rdi)
        movapd  %xmm0, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 80(%rdi)
        movapd  %xmm1, %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm8
        movsd   .LC_05(%rip), %xmm9
        mulsd   %xmm0, %xmm9
        mulsd   %xmm8, %xmm9
        addsd   48(%rdi), %xmm9
        movsd   %xmm9, 88(%rdi)
        movapd  %xmm0, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 96(%rdi)
        mulsd   %xmm1, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 104(%rdi)
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 112(%rdi)
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 120(%rdi)
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 128(%rdi)
        addq    $136, %rdi
        decl    %ecx
        jnz     .Luf

        movsd   LB+40(%rsp), %xmm0
        mulsd   LB+32(%rsp), %xmm0
        divsd   LB(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0                    # cL
        movsd   RB+40(%rsp), %xmm1
        mulsd   RB+32(%rsp), %xmm1
        divsd   RB(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1                    # cR
        movsd   LB+8(%rsp), %xmm2
        movsd   RB+8(%rsp), %xmm3
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4                    # SL
        addsd   %xmm0, %xmm2
        addsd   %xmm1, %xmm3
        maxsd   %xmm3, %xmm2                    # SR
        movsd   %xmm4, SLV(%rsp)
        movsd   %xmm2, SRV(%rsp)

        testq   %rbp, %rbp
        jz      .Lhllc
        cmpq    $0, (%r14,%r13,8)
        jne     .Lhll
        cmpq    $0, 8(%r14,%r13,8)
        je      .Lhllc
.Lhll:
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm4
        ja      .LuseFL
        ucomisd %xmm2, %xmm7
        ja      .LuseFR
        movapd  %xmm2, %xmm8
        subsd   %xmm4, %xmm8                    # SR-SL
        movapd  %xmm2, %xmm9
        mulsd   %xmm4, %xmm9                    # SR*SL
        xorl    %eax, %eax
.Lhllloop:
        movsd   LB+96(%rsp,%rax), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   RB+96(%rsp,%rax), %xmm1
        mulsd   %xmm4, %xmm1
        subsd   %xmm1, %xmm0
        movsd   RB+56(%rsp,%rax), %xmm1
        subsd   LB+56(%rsp,%rax), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, (%r15,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhllloop
        jmp     .Lvisc

.Lhllc:
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm4
        jae     .LuseFL
        ucomisd %xmm2, %xmm7
        ja      .LuseFR
        movapd  %xmm4, %xmm0
        subsd   LB+8(%rsp), %xmm0
        mulsd   LB(%rsp), %xmm0                 # lm
        movapd  %xmm2, %xmm1
        subsd   RB+8(%rsp), %xmm1
        mulsd   RB(%rsp), %xmm1                 # rm
        movapd  %xmm1, %xmm3
        mulsd   RB+8(%rsp), %xmm3
        movapd  %xmm0, %xmm5
        mulsd   LB+8(%rsp), %xmm5
        subsd   %xmm5, %xmm3
        addsd   LB+32(%rsp), %xmm3
        subsd   RB+32(%rsp), %xmm3
        movapd  %xmm1, %xmm5
        subsd   %xmm0, %xmm5
        divsd   %xmm5, %xmm3                    # qs
        movapd  %xmm3, %xmm6
        subsd   LB+8(%rsp), %xmm6
        mulsd   %xmm0, %xmm6
        addsd   LB+32(%rsp), %xmm6              # ps
        ucomisd %xmm7, %xmm3
        jae     .Lkl
        leaq    RB(%rsp), %rdi
        movapd  %xmm2, %xmm8
        jmp     .Lkd
.Lkl:
        leaq    LB(%rsp), %rdi
        movapd  %xmm4, %xmm8
.Lkd:
        movapd  %xmm8, %xmm9
        subsd   8(%rdi), %xmm9                  # nk
        movapd  %xmm8, %xmm10
        subsd   %xmm3, %xmm10                   # dk
        movsd   (%rdi), %xmm11
        mulsd   %xmm9, %xmm11
        divsd   %xmm10, %xmm11                  # Us0
        movapd  %xmm11, %xmm12
        mulsd   %xmm3, %xmm12                   # Us1
        movsd   72(%rdi), %xmm13
        mulsd   %xmm9, %xmm13
        divsd   %xmm10, %xmm13                  # Us2
        movsd   80(%rdi), %xmm14
        mulsd   %xmm9, %xmm14
        divsd   %xmm10, %xmm14                  # Us3
        movsd   88(%rdi), %xmm15
        mulsd   %xmm9, %xmm15
        movapd  %xmm6, %xmm0
        mulsd   %xmm3, %xmm0
        addsd   %xmm0, %xmm15
        movsd   32(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        subsd   %xmm0, %xmm15
        divsd   %xmm10, %xmm15                  # Us4
        subsd   56(%rdi), %xmm11
        mulsd   %xmm8, %xmm11
        addsd   96(%rdi), %xmm11
        movsd   %xmm11, (%r15)
        subsd   64(%rdi), %xmm12
        mulsd   %xmm8, %xmm12
        addsd   104(%rdi), %xmm12
        movsd   %xmm12, 8(%r15)
        subsd   72(%rdi), %xmm13
        mulsd   %xmm8, %xmm13
        addsd   112(%rdi), %xmm13
        movsd   %xmm13, 16(%r15)
        subsd   80(%rdi), %xmm14
        mulsd   %xmm8, %xmm14
        addsd   120(%rdi), %xmm14
        movsd   %xmm14, 24(%r15)
        subsd   88(%rdi), %xmm15
        mulsd   %xmm8, %xmm15
        addsd   128(%rdi), %xmm15
        movsd   %xmm15, 32(%r15)
        jmp     .Lvisc

.LuseFL:
        leaq    LB+96(%rsp), %rdi
        jmp     .Lcopy
.LuseFR:
        leaq    RB+96(%rsp), %rdi
.Lcopy:
        movsd   (%rdi), %xmm0
        movsd   %xmm0, (%r15)
        movsd   8(%rdi), %xmm0
        movsd   %xmm0, 8(%r15)
        movsd   16(%rdi), %xmm0
        movsd   %xmm0, 16(%r15)
        movsd   24(%rdi), %xmm0
        movsd   %xmm0, 24(%r15)
        movsd   32(%rdi), %xmm0
        movsd   %xmm0, 32(%r15)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

.Lvisc:
        movsd   CVISC(%rsp), %xmm15
        xorpd   %xmm14, %xmm14
        ucomisd %xmm14, %xmm15
        jne     .Ldovisc
        jp      .Ldovisc
        jmp     .Lfdone
.Ldovisc:
        leaq    -56(%r12), %r9                  # cell A = f-1
        movsd   8(%r9), %xmm13
        subsd   8(%r12), %xmm13
        maxsd   %xmm14, %xmm13
        mulsd   %xmm15, %xmm13                  # nu
        # C_A
        movsd   (%r9), %xmm0
        movsd   8(%r9), %xmm10
        movsd   16(%r9), %xmm11
        movsd   24(%r9), %xmm12
        movapd  %xmm0, %xmm1
        mulsd   %xmm10, %xmm1
        movapd  %xmm0, %xmm2
        mulsd   %xmm11, %xmm2
        movapd  %xmm0, %xmm3
        mulsd   %xmm12, %xmm3
        mulsd   %xmm10, %xmm10
        mulsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm10
        movsd   .LC_05(%rip), %xmm4
        mulsd   %xmm0, %xmm4
        mulsd   %xmm10, %xmm4
        addsd   48(%r9), %xmm4
        # C_B
        movsd   (%r12), %xmm5
        movsd   8(%r12), %xmm10
        movsd   16(%r12), %xmm11
        movsd   24(%r12), %xmm12
        movapd  %xmm5, %xmm6
        mulsd   %xmm10, %xmm6
        movapd  %xmm5, %xmm7
        mulsd   %xmm11, %xmm7
        movapd  %xmm5, %xmm8
        mulsd   %xmm12, %xmm8
        mulsd   %xmm10, %xmm10
        mulsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm12, %xmm12
        addsd   %xmm12, %xmm10
        movsd   .LC_05(%rip), %xmm9
        mulsd   %xmm5, %xmm9
        mulsd   %xmm10, %xmm9
        addsd   48(%r12), %xmm9
        # F += nu*(C_A - C_B)
        subsd   %xmm5, %xmm0
        mulsd   %xmm13, %xmm0
        addsd   (%r15), %xmm0
        movsd   %xmm0, (%r15)
        subsd   %xmm6, %xmm1
        mulsd   %xmm13, %xmm1
        addsd   8(%r15), %xmm1
        movsd   %xmm1, 8(%r15)
        subsd   %xmm7, %xmm2
        mulsd   %xmm13, %xmm2
        addsd   16(%r15), %xmm2
        movsd   %xmm2, 16(%r15)
        subsd   %xmm8, %xmm3
        mulsd   %xmm13, %xmm3
        addsd   24(%r15), %xmm3
        movsd   %xmm3, 24(%r15)
        subsd   %xmm9, %xmm4
        mulsd   %xmm13, %xmm4
        addsd   32(%r15), %xmm4
        movsd   %xmm4, 32(%r15)
.Lfdone:
        addq    $40, %r15

.Lnext:
        # right[c] becomes the left state of the next face
        movsd   CR(%rsp), %xmm0
        movsd   %xmm0, LB(%rsp)
        movsd   CR+8(%rsp), %xmm0
        movsd   %xmm0, LB+8(%rsp)
        movsd   CR+16(%rsp), %xmm0
        movsd   %xmm0, LB+16(%rsp)
        movsd   CR+24(%rsp), %xmm0
        movsd   %xmm0, LB+24(%rsp)
        movsd   CR+32(%rsp), %xmm0
        movsd   %xmm0, LB+32(%rsp)
        movsd   CR+40(%rsp), %xmm0
        movsd   %xmm0, LB+40(%rsp)
        movsd   CR+48(%rsp), %xmm0
        movsd   %xmm0, LB+48(%rsp)

        incq    %r13
        addq    $56, %r12
        cmpq    %rbx, %r13
        jle     .Lcell

        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size ni_faceflux, .-ni_faceflux

        .section .note.GNU-stack,"",@progbits
