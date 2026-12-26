# spark_faceflux: x86-64, AT&T syntax, System V ABI
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc1e99:  .double 1e-99
.Lc085:   .double 0.85
.Lc075:   .double 0.75
.Lc025:   .double 0.25
.Lone:    .double 1.0
.Lhalf:   .double 0.5
.Lc13:    .double 13.0
.Lc12:    .double 12.0
.Lc3:     .double 3.0
.Lc4:     .double 4.0
.Lc5:     .double 5.0
.Lc6:     .double 6.0
.Lc7:     .double 7.0
.Lc11:    .double 11.0
.Lc01:    .double 0.1
.Lc06:    .double 0.6
.Lc03:    .double 0.3
.Lceps:   .double 1e-36

        .text

# Stack layout (offsets from %rsp):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc
#   32  prevR[7]   (right-face state of previous cell)
#   96  curL[7]
#   160 curR[7]
#   224 UL[5], 264 FL[5], 304 UR[5], 344 FR[5], 384 out[5]
#   440 (0.85-0.75), 448 (0.75-0.25), 456 13/12

.macro SIDE st, U, F, creg
        movsd   \st+40(%rsp), %xmm0
        mulsd   \st+32(%rsp), %xmm0
        divsd   \st(%rsp), %xmm0
        sqrtsd  %xmm0, \creg
        movsd   \st+8(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   \st+16(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   \st+24(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   .Lhalf(%rip), %xmm2
        mulsd   \st(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   \st+48(%rsp), %xmm2
        movsd   %xmm2, \U+32(%rsp)
        movsd   \st(%rsp), %xmm3
        movsd   %xmm3, \U(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   \st+8(%rsp), %xmm4
        movsd   %xmm4, \U+8(%rsp)
        movsd   %xmm4, \F(%rsp)
        movapd  %xmm3, %xmm5
        mulsd   \st+16(%rsp), %xmm5
        movsd   %xmm5, \U+16(%rsp)
        movapd  %xmm3, %xmm5
        mulsd   \st+24(%rsp), %xmm5
        movsd   %xmm5, \U+24(%rsp)
        movapd  %xmm4, %xmm5
        mulsd   \st+8(%rsp), %xmm5
        addsd   \st+32(%rsp), %xmm5
        movsd   %xmm5, \F+8(%rsp)
        movapd  %xmm4, %xmm5
        mulsd   \st+16(%rsp), %xmm5
        movsd   %xmm5, \F+16(%rsp)
        movapd  %xmm4, %xmm5
        mulsd   \st+24(%rsp), %xmm5
        movsd   %xmm5, \F+24(%rsp)
        addsd   \st+32(%rsp), %xmm2
        mulsd   \st+8(%rsp), %xmm2
        movsd   %xmm2, \F+32(%rsp)
.endm

# qs in xmm6, ps in xmm7
.macro STAR st, U, F, S
        movapd  \S, %xmm0
        subsd   %xmm6, %xmm0                 # S - qs
        movapd  \S, %xmm1
        subsd   \st+8(%rsp), %xmm1
        divsd   %xmm0, %xmm1                 # r
        movsd   \st(%rsp), %xmm2
        mulsd   %xmm1, %xmm2                 # rho r
        movapd  %xmm2, %xmm3
        subsd   \U(%rsp), %xmm3
        mulsd   \S, %xmm3
        addsd   \F(%rsp), %xmm3
        movsd   %xmm3, 384(%rsp)
        movapd  %xmm2, %xmm3
        mulsd   %xmm6, %xmm3
        subsd   \U+8(%rsp), %xmm3
        mulsd   \S, %xmm3
        addsd   \F+8(%rsp), %xmm3
        movsd   %xmm3, 392(%rsp)
        movsd   \U+16(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   \U+16(%rsp), %xmm3
        mulsd   \S, %xmm3
        addsd   \F+16(%rsp), %xmm3
        movsd   %xmm3, 400(%rsp)
        movsd   \U+24(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   \U+24(%rsp), %xmm3
        mulsd   \S, %xmm3
        addsd   \F+24(%rsp), %xmm3
        movsd   %xmm3, 408(%rsp)
        movapd  %xmm7, %xmm3
        mulsd   %xmm6, %xmm3                 # ps qs
        movsd   \st+32(%rsp), %xmm4
        mulsd   \st+8(%rsp), %xmm4           # p u
        subsd   %xmm4, %xmm3
        divsd   %xmm0, %xmm3
        movsd   \U+32(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        addsd   %xmm3, %xmm4
        subsd   \U+32(%rsp), %xmm4
        mulsd   \S, %xmm4
        addsd   \F+32(%rsp), %xmm4
        movsd   %xmm4, 416(%rsp)
.endm

        .globl spark_faceflux
        .type spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $472, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movq    %rdi, %r12                   # n
        movq    %rdx, %r14                   # shock
        movq    %rcx, %r15                   # hybrid
        movq    %r8, %rbx                    # flux pointer
        leaq    168(%rsi), %r13              # pointer to cell -1
        movq    $-1, %rbp                    # c

        movsd   .Lc085(%rip), %xmm0
        subsd   .Lc075(%rip), %xmm0
        movsd   %xmm0, 440(%rsp)
        movsd   .Lc075(%rip), %xmm0
        subsd   .Lc025(%rip), %xmm0
        movsd   %xmm0, 448(%rsp)
        movsd   .Lc13(%rip), %xmm0
        divsd   .Lc12(%rip), %xmm0
        movsd   %xmm0, 456(%rsp)

.Lcell:
        # ---------------- flattening ----------------
        xorpd   %xmm14, %xmm14
        movsd   .Lone(%rip), %xmm15          # coef
        leaq    -56(%r13), %r9
        movl    $3, %ecx
.Lflat:
        movsd   64(%r9), %xmm0               # u[j+1]
        ucomisd -48(%r9), %xmm0              # vs u[j-1]
        jae     .Lflat_next
        movsd   88(%r9), %xmm1
        subsd   -24(%r9), %xmm1
        andpd   .Labsmask(%rip), %xmm1       # d
        movsd   144(%r9), %xmm2
        subsd   -80(%r9), %xmm2
        andpd   .Labsmask(%rip), %xmm2
        maxsd   .Lc1e99(%rip), %xmm2
        movapd  %xmm1, %xmm3
        divsd   %xmm2, %xmm3                 # beta
        movsd   40(%r9), %xmm4
        mulsd   32(%r9), %xmm4
        movapd  %xmm1, %xmm5
        divsd   %xmm4, %xmm5                 # z
        movsd   .Lc085(%rip), %xmm6
        subsd   %xmm3, %xmm6
        divsd   440(%rsp), %xmm6
        maxsd   %xmm14, %xmm6
        minsd   .Lone(%rip), %xmm6
        movsd   .Lc075(%rip), %xmm7
        subsd   %xmm5, %xmm7
        divsd   448(%rsp), %xmm7
        minsd   .Lone(%rip), %xmm7
        maxsd   %xmm7, %xmm6
        minsd   %xmm6, %xmm15
.Lflat_next:
        addq    $56, %r9
        decl    %ecx
        jnz     .Lflat

        # ---------------- reconstruction ----------------
        xorl    %ecx, %ecx
.Lrec:
        leaq    (%r13,%rcx), %rax
        movsd   -112(%rax), %xmm0
        movsd   -56(%rax), %xmm1
        movsd   (%rax), %xmm2
        movsd   56(%rax), %xmm3
        movsd   112(%rax), %xmm4

        # b1
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   456(%rsp), %xmm6
        movsd   .Lc4(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm0, %xmm8
        subsd   %xmm7, %xmm8
        movsd   .Lc3(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .Lc025(%rip), %xmm8
        addsd   %xmm8, %xmm6
        movapd  %xmm6, %xmm10
        # b2
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   456(%rsp), %xmm6
        movapd  %xmm1, %xmm8
        subsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .Lc025(%rip), %xmm8
        addsd   %xmm8, %xmm6
        movapd  %xmm6, %xmm11
        # b3
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   456(%rsp), %xmm6
        movsd   .Lc3(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        movsd   .Lc4(%rip), %xmm8
        mulsd   %xmm3, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc025(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm6, %xmm12
        # tau
        movapd  %xmm10, %xmm13
        subsd   %xmm12, %xmm13
        andpd   .Labsmask(%rip), %xmm13
        # c1..c3
        movapd  %xmm10, %xmm5
        addsd   .Lceps(%rip), %xmm5
        movapd  %xmm13, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .Lone(%rip), %xmm6
        movapd  %xmm6, %xmm10
        movapd  %xmm11, %xmm5
        addsd   .Lceps(%rip), %xmm5
        movapd  %xmm13, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .Lone(%rip), %xmm6
        movapd  %xmm6, %xmm11
        movapd  %xmm12, %xmm5
        addsd   .Lceps(%rip), %xmm5
        movapd  %xmm13, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .Lone(%rip), %xmm6
        movapd  %xmm6, %xmm12

        # right-face value
        movsd   .Lc01(%rip), %xmm5
        mulsd   %xmm10, %xmm5
        movsd   .Lc06(%rip), %xmm6
        mulsd   %xmm11, %xmm6
        movsd   .Lc03(%rip), %xmm7
        mulsd   %xmm12, %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        movapd  %xmm0, %xmm9
        addsd   %xmm0, %xmm9
        movsd   .Lc7(%rip), %xmm13
        mulsd   %xmm1, %xmm13
        subsd   %xmm13, %xmm9
        movsd   .Lc11(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm9
        divsd   .Lc6(%rip), %xmm9
        mulsd   %xmm9, %xmm5
        movsd   .Lc5(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        subsd   %xmm1, %xmm9
        movapd  %xmm3, %xmm13
        addsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm9
        divsd   .Lc6(%rip), %xmm9
        mulsd   %xmm9, %xmm6
        movapd  %xmm2, %xmm9
        addsd   %xmm2, %xmm9
        movsd   .Lc5(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm9
        subsd   %xmm4, %xmm9
        divsd   .Lc6(%rip), %xmm9
        mulsd   %xmm9, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        movsd   %xmm5, 160(%rsp,%rcx)

        # left-face value
        movsd   .Lc03(%rip), %xmm5
        mulsd   %xmm10, %xmm5
        movsd   .Lc06(%rip), %xmm6
        mulsd   %xmm11, %xmm6
        movsd   .Lc01(%rip), %xmm7
        mulsd   %xmm12, %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        movsd   .Lc5(%rip), %xmm9
        mulsd   %xmm1, %xmm9
        subsd   %xmm0, %xmm9
        movapd  %xmm2, %xmm13
        addsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm9
        divsd   .Lc6(%rip), %xmm9
        mulsd   %xmm9, %xmm5
        movapd  %xmm1, %xmm9
        addsd   %xmm1, %xmm9
        movsd   .Lc5(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm9
        subsd   %xmm3, %xmm9
        divsd   .Lc6(%rip), %xmm9
        mulsd   %xmm9, %xmm6
        movsd   .Lc11(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   .Lc7(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        subsd   %xmm13, %xmm9
        movapd  %xmm4, %xmm13
        addsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm9
        divsd   .Lc6(%rip), %xmm9
        mulsd   %xmm9, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5                 # L

        # mix with cell value
        movsd   .Lone(%rip), %xmm13
        subsd   %xmm15, %xmm13
        mulsd   %xmm2, %xmm13                # (1-coef)*s2
        mulsd   %xmm15, %xmm5
        addsd   %xmm13, %xmm5                # L
        movsd   160(%rsp,%rcx), %xmm6
        mulsd   %xmm15, %xmm6
        addsd   %xmm13, %xmm6                # R
        movapd  %xmm6, %xmm7
        subsd   %xmm2, %xmm7
        movapd  %xmm2, %xmm8
        subsd   %xmm5, %xmm8
        mulsd   %xmm8, %xmm7
        ucomisd %xmm14, %xmm7
        ja      1f
        movapd  %xmm2, %xmm5
        movapd  %xmm2, %xmm6
1:
        movsd   %xmm5, 96(%rsp,%rcx)
        movsd   %xmm6, 160(%rsp,%rcx)
        addq    $8, %rcx
        cmpq    $56, %rcx
        jne     .Lrec

        # floors
        movsd   8(%rsp), %xmm0
        movsd   96(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 96(%rsp)
        movsd   160(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 160(%rsp)
        movsd   16(%rsp), %xmm0
        movsd   128(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 128(%rsp)
        movsd   192(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 192(%rsp)

        testq   %rbp, %rbp
        js      .Lskip

        # ---------------- face f = c ----------------
        xorpd   %xmm15, %xmm15
        movsd   32(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     2f
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero
2:
        movsd   96(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     3f
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero
3:
        movsd   64(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     4f
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero
4:
        movsd   128(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     5f
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero
5:
        SIDE    32, 224, 264, %xmm8
        SIDE    96, 304, 344, %xmm9

        movsd   40(%rsp), %xmm10
        subsd   %xmm8, %xmm10
        movsd   104(%rsp), %xmm11
        subsd   %xmm9, %xmm11
        minsd   %xmm11, %xmm10               # SL
        movsd   40(%rsp), %xmm12
        addsd   %xmm8, %xmm12
        movsd   104(%rsp), %xmm13
        addsd   %xmm9, %xmm13
        maxsd   %xmm13, %xmm12               # SR

        testq   %r15, %r15
        jz      .Lhllc
        cmpq    $0, (%r14,%rbp,8)
        jne     .Lhll
        cmpq    $0, 8(%r14,%rbp,8)
        jne     .Lhll

.Lhllc:
        ucomisd %xmm15, %xmm10
        jae     .LuseFL
        movapd  %xmm12, %xmm0
        subsd   104(%rsp), %xmm0             # SR-uR
        movsd   96(%rsp), %xmm1
        mulsd   %xmm0, %xmm1                 # rhoR(SR-uR)
        movsd   96(%rsp), %xmm2
        mulsd   104(%rsp), %xmm2
        mulsd   %xmm0, %xmm2                 # rhoR uR (SR-uR)
        movapd  %xmm10, %xmm3
        subsd   40(%rsp), %xmm3              # SL-uL
        movsd   32(%rsp), %xmm5
        mulsd   %xmm3, %xmm5                 # rhoL(SL-uL)
        movsd   32(%rsp), %xmm4
        mulsd   40(%rsp), %xmm4
        mulsd   %xmm3, %xmm4                 # rhoL uL (SL-uL)
        subsd   %xmm4, %xmm2
        addsd   64(%rsp), %xmm2
        subsd   128(%rsp), %xmm2
        subsd   %xmm5, %xmm1
        movapd  %xmm2, %xmm6
        divsd   %xmm1, %xmm6                 # qs
        movapd  %xmm6, %xmm7
        subsd   40(%rsp), %xmm7
        mulsd   %xmm5, %xmm7
        addsd   64(%rsp), %xmm7              # ps
        ucomisd %xmm15, %xmm6
        jae     .LstarL
        ucomisd %xmm15, %xmm12
        jae     .LstarR
        jmp     .LuseFR
.LstarL:
        STAR    32, 224, 264, %xmm10
        jmp     .Lvisc
.LstarR:
        STAR    96, 304, 344, %xmm12
        jmp     .Lvisc

.Lhll:
        ucomisd %xmm15, %xmm10
        ja      .LuseFL
        ucomisd %xmm15, %xmm12
        jb      .LuseFR
        movapd  %xmm12, %xmm13
        subsd   %xmm10, %xmm13               # SR-SL
        movapd  %xmm12, %xmm14
        mulsd   %xmm10, %xmm14               # SR*SL
        xorl    %eax, %eax
6:
        movsd   264(%rsp,%rax), %xmm0
        mulsd   %xmm12, %xmm0
        movsd   344(%rsp,%rax), %xmm1
        mulsd   %xmm10, %xmm1
        subsd   %xmm1, %xmm0
        movsd   304(%rsp,%rax), %xmm1
        subsd   224(%rsp,%rax), %xmm1
        mulsd   %xmm14, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, 384(%rsp,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     6b
        jmp     .Lvisc

.LuseFL:
        movups  264(%rsp), %xmm0
        movups  %xmm0, 384(%rsp)
        movups  280(%rsp), %xmm0
        movups  %xmm0, 400(%rsp)
        movsd   296(%rsp), %xmm0
        movsd   %xmm0, 416(%rsp)
        jmp     .Lvisc
.LuseFR:
        movups  344(%rsp), %xmm0
        movups  %xmm0, 384(%rsp)
        movups  360(%rsp), %xmm0
        movups  %xmm0, 400(%rsp)
        movsd   376(%rsp), %xmm0
        movsd   %xmm0, 416(%rsp)
        jmp     .Lvisc
.Lzero:
        xorpd   %xmm0, %xmm0
        movups  %xmm0, 384(%rsp)
        movups  %xmm0, 400(%rsp)
        movsd   %xmm0, 416(%rsp)

.Lvisc:
        xorpd   %xmm15, %xmm15
        movsd   -48(%r13), %xmm0
        subsd   8(%r13), %xmm0
        maxsd   %xmm15, %xmm0
        mulsd   24(%rsp), %xmm0              # nu
        # mass
        movsd   -56(%r13), %xmm1
        subsd   (%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   384(%rsp), %xmm1
        movsd   %xmm1, (%rbx)
        # x-mom
        movsd   -56(%r13), %xmm1
        mulsd   -48(%r13), %xmm1
        movsd   (%r13), %xmm2
        mulsd   8(%r13), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   392(%rsp), %xmm1
        movsd   %xmm1, 8(%rbx)
        # y-mom
        movsd   -56(%r13), %xmm1
        mulsd   -40(%r13), %xmm1
        movsd   (%r13), %xmm2
        mulsd   16(%r13), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   400(%rsp), %xmm1
        movsd   %xmm1, 16(%rbx)
        # z-mom
        movsd   -56(%r13), %xmm1
        mulsd   -32(%r13), %xmm1
        movsd   (%r13), %xmm2
        mulsd   24(%r13), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   408(%rsp), %xmm1
        movsd   %xmm1, 24(%rbx)
        # energy A
        movsd   -48(%r13), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%r13), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        movsd   -32(%r13), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        mulsd   -56(%r13), %xmm1
        mulsd   .Lhalf(%rip), %xmm1
        addsd   -8(%r13), %xmm1
        # energy B
        movsd   8(%r13), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%r13), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%r13), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   (%r13), %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   48(%r13), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   416(%rsp), %xmm1
        movsd   %xmm1, 32(%rbx)
        addq    $40, %rbx

.Lskip:
        movups  160(%rsp), %xmm0
        movups  %xmm0, 32(%rsp)
        movups  176(%rsp), %xmm0
        movups  %xmm0, 48(%rsp)
        movups  192(%rsp), %xmm0
        movups  %xmm0, 64(%rsp)
        movsd   208(%rsp), %xmm0
        movsd   %xmm0, 80(%rsp)

        incq    %rbp
        addq    $56, %r13
        cmpq    %r12, %rbp
        jle     .Lcell

        addq    $472, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size spark_faceflux, .-spark_faceflux

        .section .note.GNU-stack,"",@progbits
