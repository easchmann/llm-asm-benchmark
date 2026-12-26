# ni_faceflux - GNU as, AT&T syntax, x86-64 SysV
#
# Stack layout (offsets from %rsp):
#   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 flattening coef
#   64  curL[7]   (left-face state of current cell)
#   128 curR[7]   (right-face state of current cell)
#   192 prevR[7]  (right-face state of previous cell)
#   256 UL[5], 296 UR[5], 336 FL[5], 376 FR[5]
#   416 csL, 424 csR

        .section .rodata
        .align 16
.LABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LONE:  .double 1.0
.LHALF: .double 0.5
.LTHREE:.double 3.0
.LFIVE: .double 5.0
.LSIX:  .double 6.0
.LSEVEN:.double 7.0
.LELEV: .double 11.0
.LC1312:.double 1.0833333333333333
.LQUART:.double 0.25
.LP1:   .double 0.1
.LP3:   .double 0.3
.LP6:   .double 0.6
.LEPS36:.double 1e-36
.LT99:  .double 1e-99
.LC085: .double 0.85
.LC010: .double 0.10
.LC075: .double 0.75
.LC050: .double 0.50

        .text

.macro SIDE W, U, F, CS
        movsd \W(%rsp),%xmm0
        movsd \W+8(%rsp),%xmm1
        movsd \W+16(%rsp),%xmm2
        movsd \W+24(%rsp),%xmm3
        movsd \W+32(%rsp),%xmm4
        movsd \W+40(%rsp),%xmm5
        movsd \W+48(%rsp),%xmm6
        movapd %xmm5,%xmm7
        mulsd %xmm4,%xmm7
        divsd %xmm0,%xmm7
        sqrtsd %xmm7,%xmm7
        movsd %xmm7,\CS(%rsp)
        movsd %xmm0,\U(%rsp)
        movapd %xmm0,%xmm8
        mulsd %xmm1,%xmm8
        movsd %xmm8,\U+8(%rsp)
        movapd %xmm0,%xmm9
        mulsd %xmm2,%xmm9
        movsd %xmm9,\U+16(%rsp)
        movapd %xmm0,%xmm10
        mulsd %xmm3,%xmm10
        movsd %xmm10,\U+24(%rsp)
        movapd %xmm1,%xmm11
        mulsd %xmm1,%xmm11
        movapd %xmm2,%xmm12
        mulsd %xmm2,%xmm12
        addsd %xmm12,%xmm11
        movapd %xmm3,%xmm12
        mulsd %xmm3,%xmm12
        addsd %xmm12,%xmm11
        mulsd %xmm0,%xmm11
        mulsd .LHALF(%rip),%xmm11
        addsd %xmm6,%xmm11
        movsd %xmm11,\U+32(%rsp)
        movsd %xmm8,\F(%rsp)
        mulsd %xmm1,%xmm8
        addsd %xmm4,%xmm8
        movsd %xmm8,\F+8(%rsp)
        mulsd %xmm1,%xmm9
        movsd %xmm9,\F+16(%rsp)
        mulsd %xmm1,%xmm10
        movsd %xmm10,\F+24(%rsp)
        addsd %xmm4,%xmm11
        mulsd %xmm1,%xmm11
        movsd %xmm11,\F+32(%rsp)
.endm

.macro COPY5 SRC
        movsd \SRC(%rsp),%xmm0
        movsd %xmm0,(%rbx)
        movsd \SRC+8(%rsp),%xmm0
        movsd %xmm0,8(%rbx)
        movsd \SRC+16(%rsp),%xmm0
        movsd %xmm0,16(%rbx)
        movsd \SRC+24(%rsp),%xmm0
        movsd %xmm0,24(%rbx)
        movsd \SRC+32(%rsp),%xmm0
        movsd %xmm0,32(%rbx)
.endm

        .globl ni_faceflux
        .type ni_faceflux,@function
ni_faceflux:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15
        sub $520,%rsp
        movsd %xmm0,0(%rsp)
        movsd %xmm1,8(%rsp)
        movsd %xmm2,16(%rsp)
        movsd %xmm3,24(%rsp)
        mov %rdi,%r12
        lea 112(%rsi),%r13          # cell -1
        mov %rdx,%r14
        mov %rcx,%r15
        mov %r8,%rbx
        mov $-1,%rbp

.Lcell:
        cmp %r12,%rbp
        jg .Ldone

        # ---- flattening ----
        movsd 88(%r13),%xmm0
        subsd -24(%r13),%xmm0
        andpd .LABS(%rip),%xmm0             # d
        movsd 144(%r13),%xmm1
        subsd -80(%r13),%xmm1
        andpd .LABS(%rip),%xmm1
        maxsd .LT99(%rip),%xmm1
        movapd %xmm0,%xmm2
        divsd %xmm1,%xmm2                   # b
        movsd 40(%r13),%xmm3
        mulsd 32(%r13),%xmm3
        movapd %xmm0,%xmm4
        divsd %xmm3,%xmm4                   # z
        movsd .LONE(%rip),%xmm5
        movsd 64(%r13),%xmm6
        ucomisd 8(%r13),%xmm6
        jae .Lflatdone
        movsd .LC085(%rip),%xmm7
        subsd %xmm2,%xmm7
        divsd .LC010(%rip),%xmm7
        xorpd %xmm8,%xmm8
        maxsd %xmm8,%xmm7
        minsd %xmm5,%xmm7
        movsd .LC075(%rip),%xmm9
        subsd %xmm4,%xmm9
        divsd .LC050(%rip),%xmm9
        minsd %xmm5,%xmm9
        maxsd %xmm9,%xmm7
        minsd %xmm5,%xmm7
        movapd %xmm7,%xmm5
.Lflatdone:
        movsd %xmm5,32(%rsp)

        # ---- reconstruction ----
        xor %r10d,%r10d
        mov %r13,%r9
.Lvar:
        movsd -112(%r9),%xmm0
        movsd -56(%r9),%xmm1
        movsd (%r9),%xmm2
        movsd 56(%r9),%xmm3
        movsd 112(%r9),%xmm4

        # b1
        movapd %xmm1,%xmm8
        addsd %xmm8,%xmm8
        movapd %xmm0,%xmm5
        subsd %xmm8,%xmm5
        addsd %xmm2,%xmm5
        movapd %xmm0,%xmm9
        subsd %xmm8,%xmm9
        subsd %xmm8,%xmm9
        movapd %xmm2,%xmm10
        mulsd .LTHREE(%rip),%xmm10
        addsd %xmm10,%xmm9
        mulsd %xmm5,%xmm5
        mulsd .LC1312(%rip),%xmm5
        mulsd %xmm9,%xmm9
        mulsd .LQUART(%rip),%xmm9
        addsd %xmm9,%xmm5
        # b2
        movapd %xmm2,%xmm8
        addsd %xmm8,%xmm8
        movapd %xmm1,%xmm6
        subsd %xmm8,%xmm6
        addsd %xmm3,%xmm6
        movapd %xmm1,%xmm9
        subsd %xmm3,%xmm9
        mulsd %xmm6,%xmm6
        mulsd .LC1312(%rip),%xmm6
        mulsd %xmm9,%xmm9
        mulsd .LQUART(%rip),%xmm9
        addsd %xmm9,%xmm6
        # b3
        movapd %xmm3,%xmm8
        addsd %xmm8,%xmm8
        movapd %xmm2,%xmm7
        subsd %xmm8,%xmm7
        addsd %xmm4,%xmm7
        movapd %xmm2,%xmm9
        mulsd .LTHREE(%rip),%xmm9
        subsd %xmm8,%xmm9
        subsd %xmm8,%xmm9
        addsd %xmm4,%xmm9
        mulsd %xmm7,%xmm7
        mulsd .LC1312(%rip),%xmm7
        mulsd %xmm9,%xmm9
        mulsd .LQUART(%rip),%xmm9
        addsd %xmm9,%xmm7
        # tau
        movapd %xmm5,%xmm8
        subsd %xmm7,%xmm8
        andpd .LABS(%rip),%xmm8
        # c1, c2, c3
        addsd .LEPS36(%rip),%xmm5
        movapd %xmm8,%xmm9
        divsd %xmm5,%xmm9
        addsd .LONE(%rip),%xmm9
        addsd .LEPS36(%rip),%xmm6
        movapd %xmm8,%xmm10
        divsd %xmm6,%xmm10
        addsd .LONE(%rip),%xmm10
        addsd .LEPS36(%rip),%xmm7
        movapd %xmm8,%xmm11
        divsd %xmm7,%xmm11
        addsd .LONE(%rip),%xmm11

        # right-face weights
        movapd %xmm9,%xmm12
        mulsd .LP1(%rip),%xmm12
        movapd %xmm10,%xmm13
        mulsd .LP6(%rip),%xmm13
        movapd %xmm11,%xmm14
        mulsd .LP3(%rip),%xmm14
        # p1
        movapd %xmm0,%xmm5
        addsd %xmm5,%xmm5
        movapd %xmm1,%xmm8
        mulsd .LSEVEN(%rip),%xmm8
        subsd %xmm8,%xmm5
        movapd %xmm2,%xmm8
        mulsd .LELEV(%rip),%xmm8
        addsd %xmm8,%xmm5
        divsd .LSIX(%rip),%xmm5
        mulsd %xmm12,%xmm5
        # p2
        movapd %xmm2,%xmm6
        mulsd .LFIVE(%rip),%xmm6
        subsd %xmm1,%xmm6
        movapd %xmm3,%xmm7
        addsd %xmm7,%xmm7
        addsd %xmm7,%xmm6
        divsd .LSIX(%rip),%xmm6
        mulsd %xmm13,%xmm6
        addsd %xmm6,%xmm5
        # p3
        movapd %xmm2,%xmm6
        addsd %xmm6,%xmm6
        movapd %xmm3,%xmm7
        mulsd .LFIVE(%rip),%xmm7
        addsd %xmm7,%xmm6
        subsd %xmm4,%xmm6
        divsd .LSIX(%rip),%xmm6
        mulsd %xmm14,%xmm6
        addsd %xmm6,%xmm5
        movapd %xmm12,%xmm6
        addsd %xmm13,%xmm6
        addsd %xmm14,%xmm6
        divsd %xmm6,%xmm5                   # R raw

        # left-face weights
        movapd %xmm9,%xmm12
        mulsd .LP3(%rip),%xmm12
        movapd %xmm11,%xmm14
        mulsd .LP1(%rip),%xmm14
        # q1
        movapd %xmm1,%xmm15
        mulsd .LFIVE(%rip),%xmm15
        subsd %xmm0,%xmm15
        movapd %xmm2,%xmm8
        addsd %xmm8,%xmm8
        addsd %xmm8,%xmm15
        divsd .LSIX(%rip),%xmm15
        mulsd %xmm12,%xmm15
        # q2
        movapd %xmm1,%xmm7
        addsd %xmm7,%xmm7
        movapd %xmm2,%xmm8
        mulsd .LFIVE(%rip),%xmm8
        addsd %xmm8,%xmm7
        subsd %xmm3,%xmm7
        divsd .LSIX(%rip),%xmm7
        mulsd %xmm13,%xmm7
        addsd %xmm7,%xmm15
        # q3
        movapd %xmm2,%xmm7
        mulsd .LELEV(%rip),%xmm7
        movapd %xmm3,%xmm8
        mulsd .LSEVEN(%rip),%xmm8
        subsd %xmm8,%xmm7
        movapd %xmm4,%xmm8
        addsd %xmm8,%xmm8
        addsd %xmm8,%xmm7
        divsd .LSIX(%rip),%xmm7
        mulsd %xmm14,%xmm7
        addsd %xmm7,%xmm15
        movapd %xmm12,%xmm6
        addsd %xmm13,%xmm6
        addsd %xmm14,%xmm6
        divsd %xmm6,%xmm15                  # L raw

        # mixing with flattening coefficient
        movsd 32(%rsp),%xmm9
        movsd .LONE(%rip),%xmm10
        subsd %xmm9,%xmm10
        mulsd %xmm9,%xmm5
        movapd %xmm10,%xmm8
        mulsd %xmm2,%xmm8
        addsd %xmm8,%xmm5
        mulsd %xmm9,%xmm15
        movapd %xmm10,%xmm8
        mulsd %xmm2,%xmm8
        addsd %xmm8,%xmm15
        # monotonicity check
        movapd %xmm5,%xmm6
        subsd %xmm2,%xmm6
        movapd %xmm2,%xmm7
        subsd %xmm15,%xmm7
        mulsd %xmm7,%xmm6
        xorpd %xmm8,%xmm8
        ucomisd %xmm8,%xmm6
        ja .Lkeep
        movapd %xmm2,%xmm5
        movapd %xmm2,%xmm15
.Lkeep:
        movsd %xmm5,128(%rsp,%r10,8)
        movsd %xmm15,64(%rsp,%r10,8)
        add $8,%r9
        inc %r10
        cmp $7,%r10
        jl .Lvar

        # floors
        movsd 64(%rsp),%xmm0
        maxsd 8(%rsp),%xmm0
        movsd %xmm0,64(%rsp)
        movsd 128(%rsp),%xmm0
        maxsd 8(%rsp),%xmm0
        movsd %xmm0,128(%rsp)
        movsd 96(%rsp),%xmm0
        maxsd 16(%rsp),%xmm0
        movsd %xmm0,96(%rsp)
        movsd 160(%rsp),%xmm0
        maxsd 16(%rsp),%xmm0
        movsd %xmm0,160(%rsp)

        test %rbp,%rbp
        js .Lnext

        # ---- Riemann solver at face f = rbp ----
        movsd 192(%rsp),%xmm0
        minsd 64(%rsp),%xmm0
        minsd 224(%rsp),%xmm0
        minsd 96(%rsp),%xmm0
        ucomisd 0(%rsp),%xmm0
        jb .Lzero

        SIDE 192, 256, 336, 416
        SIDE 64, 296, 376, 424

        movsd 200(%rsp),%xmm0
        subsd 416(%rsp),%xmm0
        movsd 72(%rsp),%xmm1
        subsd 424(%rsp),%xmm1
        minsd %xmm1,%xmm0                   # SL
        movsd 200(%rsp),%xmm2
        addsd 416(%rsp),%xmm2
        movsd 72(%rsp),%xmm3
        addsd 424(%rsp),%xmm3
        maxsd %xmm3,%xmm2                   # SR
        xorpd %xmm15,%xmm15

        test %r15,%r15
        jz .Lhllc
        cmpq $0,(%r14,%rbp,8)
        jne .Lhll
        cmpq $0,8(%r14,%rbp,8)
        jne .Lhll
        jmp .Lhllc

.Lhll:
        ucomisd %xmm15,%xmm0
        ja .LuseFL
        ucomisd %xmm15,%xmm2
        jb .LuseFR
        movapd %xmm2,%xmm3
        subsd %xmm0,%xmm3                   # SR-SL
        movapd %xmm2,%xmm4
        mulsd %xmm0,%xmm4                   # SR*SL
        xor %r10d,%r10d
.Lhllloop:
        movsd 336(%rsp,%r10,8),%xmm5
        mulsd %xmm2,%xmm5
        movsd 376(%rsp,%r10,8),%xmm6
        mulsd %xmm0,%xmm6
        subsd %xmm6,%xmm5
        movsd 296(%rsp,%r10,8),%xmm7
        subsd 256(%rsp,%r10,8),%xmm7
        mulsd %xmm4,%xmm7
        addsd %xmm7,%xmm5
        divsd %xmm3,%xmm5
        movsd %xmm5,(%rbx,%r10,8)
        inc %r10
        cmp $5,%r10
        jl .Lhllloop
        jmp .Lvisc

.LuseFL:
        COPY5 336
        jmp .Lvisc
.LuseFR:
        COPY5 376
        jmp .Lvisc

.Lhllc:
        ucomisd %xmm15,%xmm0
        jae .LuseFL
        ucomisd %xmm15,%xmm2
        jb .LuseFR
        movapd %xmm0,%xmm3
        subsd 200(%rsp),%xmm3
        mulsd 192(%rsp),%xmm3               # mL
        movapd %xmm2,%xmm4
        subsd 72(%rsp),%xmm4
        mulsd 64(%rsp),%xmm4                # mR
        movapd %xmm4,%xmm5
        mulsd 72(%rsp),%xmm5
        movapd %xmm3,%xmm6
        mulsd 200(%rsp),%xmm6
        subsd %xmm6,%xmm5
        addsd 224(%rsp),%xmm5
        subsd 96(%rsp),%xmm5
        movapd %xmm4,%xmm6
        subsd %xmm3,%xmm6
        divsd %xmm6,%xmm5                   # qs
        movapd %xmm5,%xmm6
        subsd 200(%rsp),%xmm6
        mulsd %xmm3,%xmm6
        addsd 224(%rsp),%xmm6               # ps
        ucomisd %xmm15,%xmm5
        jae .Lhllcleft
        lea 64(%rsp),%rax
        lea 296(%rsp),%rcx
        lea 376(%rsp),%rdx
        movapd %xmm2,%xmm7
        jmp .Lhllcstar
.Lhllcleft:
        lea 192(%rsp),%rax
        lea 256(%rsp),%rcx
        lea 336(%rsp),%rdx
        movapd %xmm0,%xmm7
.Lhllcstar:
        movapd %xmm7,%xmm8
        subsd 8(%rax),%xmm8                 # k
        movapd %xmm7,%xmm9
        subsd %xmm5,%xmm9                   # d
        movapd %xmm8,%xmm10
        divsd %xmm9,%xmm10                  # k/d
        movsd (%rax),%xmm11
        mulsd %xmm10,%xmm11                 # star0
        movapd %xmm11,%xmm12
        mulsd %xmm5,%xmm12                  # star1
        movsd 16(%rax),%xmm13
        mulsd %xmm11,%xmm13                 # star2
        movsd 24(%rax),%xmm14
        mulsd %xmm11,%xmm14                 # star3
        movsd 32(%rcx),%xmm3
        mulsd %xmm8,%xmm3
        movapd %xmm6,%xmm4
        mulsd %xmm5,%xmm4
        addsd %xmm4,%xmm3
        movsd 32(%rax),%xmm4
        mulsd 8(%rax),%xmm4
        subsd %xmm4,%xmm3
        divsd %xmm9,%xmm3                   # star4

        subsd (%rcx),%xmm11
        mulsd %xmm7,%xmm11
        addsd (%rdx),%xmm11
        movsd %xmm11,(%rbx)
        subsd 8(%rcx),%xmm12
        mulsd %xmm7,%xmm12
        addsd 8(%rdx),%xmm12
        movsd %xmm12,8(%rbx)
        subsd 16(%rcx),%xmm13
        mulsd %xmm7,%xmm13
        addsd 16(%rdx),%xmm13
        movsd %xmm13,16(%rbx)
        subsd 24(%rcx),%xmm14
        mulsd %xmm7,%xmm14
        addsd 24(%rdx),%xmm14
        movsd %xmm14,24(%rbx)
        subsd 32(%rcx),%xmm3
        mulsd %xmm7,%xmm3
        addsd 32(%rdx),%xmm3
        movsd %xmm3,32(%rbx)
        jmp .Lvisc

.Lzero:
        xorpd %xmm0,%xmm0
        movsd %xmm0,(%rbx)
        movsd %xmm0,8(%rbx)
        movsd %xmm0,16(%rbx)
        movsd %xmm0,24(%rbx)
        movsd %xmm0,32(%rbx)

.Lvisc:
        movsd 24(%rsp),%xmm0
        xorpd %xmm1,%xmm1
        ucomisd %xmm1,%xmm0
        je .Lnovisc
        movsd -48(%r13),%xmm2
        subsd 8(%r13),%xmm2
        maxsd %xmm1,%xmm2
        mulsd %xmm0,%xmm2                   # nu
        movsd -56(%r13),%xmm3               # rhoA
        movsd (%r13),%xmm4                  # rhoB
        movapd %xmm3,%xmm5
        subsd %xmm4,%xmm5
        mulsd %xmm2,%xmm5
        addsd (%rbx),%xmm5
        movsd %xmm5,(%rbx)

        movsd -48(%r13),%xmm5
        mulsd %xmm3,%xmm5
        movsd 8(%r13),%xmm6
        mulsd %xmm4,%xmm6
        subsd %xmm6,%xmm5
        mulsd %xmm2,%xmm5
        addsd 8(%rbx),%xmm5
        movsd %xmm5,8(%rbx)

        movsd -40(%r13),%xmm5
        mulsd %xmm3,%xmm5
        movsd 16(%r13),%xmm6
        mulsd %xmm4,%xmm6
        subsd %xmm6,%xmm5
        mulsd %xmm2,%xmm5
        addsd 16(%rbx),%xmm5
        movsd %xmm5,16(%rbx)

        movsd -32(%r13),%xmm5
        mulsd %xmm3,%xmm5
        movsd 24(%r13),%xmm6
        mulsd %xmm4,%xmm6
        subsd %xmm6,%xmm5
        mulsd %xmm2,%xmm5
        addsd 24(%rbx),%xmm5
        movsd %xmm5,24(%rbx)

        # energy A
        movsd -48(%r13),%xmm5
        mulsd %xmm5,%xmm5
        movsd -40(%r13),%xmm7
        mulsd %xmm7,%xmm7
        addsd %xmm7,%xmm5
        movsd -32(%r13),%xmm7
        mulsd %xmm7,%xmm7
        addsd %xmm7,%xmm5
        mulsd %xmm3,%xmm5
        mulsd .LHALF(%rip),%xmm5
        addsd -8(%r13),%xmm5
        # energy B
        movsd 8(%r13),%xmm6
        mulsd %xmm6,%xmm6
        movsd 16(%r13),%xmm7
        mulsd %xmm7,%xmm7
        addsd %xmm7,%xmm6
        movsd 24(%r13),%xmm7
        mulsd %xmm7,%xmm7
        addsd %xmm7,%xmm6
        mulsd %xmm4,%xmm6
        mulsd .LHALF(%rip),%xmm6
        addsd 48(%r13),%xmm6
        subsd %xmm6,%xmm5
        mulsd %xmm2,%xmm5
        addsd 32(%rbx),%xmm5
        movsd %xmm5,32(%rbx)
.Lnovisc:
        add $40,%rbx

.Lnext:
        movsd 128(%rsp),%xmm0
        movsd %xmm0,192(%rsp)
        movsd 136(%rsp),%xmm0
        movsd %xmm0,200(%rsp)
        movsd 144(%rsp),%xmm0
        movsd %xmm0,208(%rsp)
        movsd 152(%rsp),%xmm0
        movsd %xmm0,216(%rsp)
        movsd 160(%rsp),%xmm0
        movsd %xmm0,224(%rsp)
        movsd 168(%rsp),%xmm0
        movsd %xmm0,232(%rsp)
        movsd 176(%rsp),%xmm0
        movsd %xmm0,240(%rsp)
        inc %rbp
        add $56,%r13
        jmp .Lcell

.Ldone:
        add $520,%rsp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret
        .size ni_faceflux, .-ni_faceflux

        .section .note.GNU-stack,"",@progbits
