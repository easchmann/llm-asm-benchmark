# spark_faceflux: x86-64 SysV, AT&T syntax
# Rounding matches the C reference:
#  - No FMA; operations run in C's left-to-right order.
#  - Folded constants (13/12, k/6, 0.85-0.75) are computed once at runtime
#    with divsd/subsd so they round exactly as the compiler would.
#  - Ternary min/max patterns use minsd/maxsd, which have the same semantics.
#  - Comparisons are arranged so that NaN gives "false", as in C.

        .section .rodata
        .align 16
.LABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGN: .quad 0x8000000000000000, 0x8000000000000000
.LONE:  .double 1.0
.LTWO:  .double 2.0
.LTHREE:.double 3.0
.LFOUR: .double 4.0
.LHALF: .double 0.5
.LQUART:.double 0.25
.LE36:  .double 1e-36
.LE99:  .double 1e-99
.LP1:   .double 0.1
.LP6:   .double 0.6
.LP3:   .double 0.3
.LP85:  .double 0.85
.LP75:  .double 0.75
.LC13:  .double 13.0
.LC12:  .double 12.0
.LC6:   .double 6.0
.LCM7:  .double -7.0
.LC11:  .double 11.0
.LCM1:  .double -1.0
.LC5:   .double 5.0

        .text
        .globl spark_faceflux
        .type spark_faceflux, @function
spark_faceflux:
        pushq %rbp
        pushq %rbx
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        subq $472, %rsp
        movq %rdi, %r12
        movq %rsi, %r13
        movq %rdx, %r14
        movq %rcx, %r15
        movq %r8, %rbx
        movsd %xmm0, 368(%rsp)
        movsd %xmm1, 376(%rsp)
        movsd %xmm2, 384(%rsp)
        movsd %xmm3, 392(%rsp)
        movsd .LC13(%rip), %xmm4
        divsd .LC12(%rip), %xmm4
        movsd %xmm4, 400(%rsp)
        movsd .LTWO(%rip), %xmm4
        divsd .LC6(%rip), %xmm4
        movsd %xmm4, 408(%rsp)
        movsd .LCM7(%rip), %xmm4
        divsd .LC6(%rip), %xmm4
        movsd %xmm4, 416(%rsp)
        movsd .LC11(%rip), %xmm4
        divsd .LC6(%rip), %xmm4
        movsd %xmm4, 424(%rsp)
        movsd .LCM1(%rip), %xmm4
        divsd .LC6(%rip), %xmm4
        movsd %xmm4, 432(%rsp)
        movsd .LC5(%rip), %xmm4
        divsd .LC6(%rip), %xmm4
        movsd %xmm4, 440(%rsp)
        movsd .LP85(%rip), %xmm4
        subsd .LP75(%rip), %xmm4
        movsd %xmm4, 448(%rsp)

        movq $-1, %rbp
.Lloop:
        leaq 4(%rbp), %rax
        imulq $56, %rax, %rax
        leaq (%r13,%rax), %r9

        # ---------- flattening ----------
        movsd .LONE(%rip), %xmm15
        leaq -56(%r9), %r10
        movl $3, %ecx
.Lflat:
        movsd 88(%r10), %xmm0
        subsd -24(%r10), %xmm0
        movsd 144(%r10), %xmm1
        subsd -80(%r10), %xmm1
        andpd .LABS(%rip), %xmm0
        andpd .LABS(%rip), %xmm1
        maxsd .LE99(%rip), %xmm1
        movapd %xmm0, %xmm2
        divsd %xmm1, %xmm2
        movsd 40(%r10), %xmm4
        mulsd 32(%r10), %xmm4
        movapd %xmm0, %xmm3
        divsd %xmm4, %xmm3
        movsd .LP85(%rip), %xmm5
        subsd %xmm2, %xmm5
        divsd 448(%rsp), %xmm5
        minsd .LONE(%rip), %xmm5
        xorpd %xmm6, %xmm6
        maxsd %xmm6, %xmm5
        movsd 64(%r10), %xmm7
        movsd -48(%r10), %xmm8
        ucomisd %xmm7, %xmm8
        ja .Lfcomp
        movsd .LONE(%rip), %xmm5
        jmp .Lfmin
.Lfcomp:
        movsd .LP75(%rip), %xmm9
        subsd %xmm3, %xmm9
        divsd .LHALF(%rip), %xmm9
        minsd .LONE(%rip), %xmm9
        maxsd %xmm9, %xmm5
.Lfmin:
        minsd %xmm5, %xmm15
        addq $56, %r10
        decl %ecx
        jnz .Lflat

        # ---------- reconstruct ----------
        movsd .LONE(%rip), %xmm14
        subsd %xmm15, %xmm14
        movq %r9, %r10
        xorl %eax, %eax
.Lrec:
        movsd -112(%r10), %xmm0
        movsd -56(%r10), %xmm1
        movsd (%r10), %xmm2
        movsd 56(%r10), %xmm3
        movsd 112(%r10), %xmm4
        # b1
        movapd %xmm1, %xmm9
        mulsd .LTWO(%rip), %xmm9
        movapd %xmm0, %xmm8
        subsd %xmm9, %xmm8
        addsd %xmm2, %xmm8
        movapd %xmm1, %xmm9
        mulsd .LFOUR(%rip), %xmm9
        movapd %xmm0, %xmm10
        subsd %xmm9, %xmm10
        movapd %xmm2, %xmm9
        mulsd .LTHREE(%rip), %xmm9
        addsd %xmm9, %xmm10
        mulsd %xmm8, %xmm8
        mulsd 400(%rsp), %xmm8
        mulsd %xmm10, %xmm10
        mulsd .LQUART(%rip), %xmm10
        addsd %xmm10, %xmm8
        movapd %xmm8, %xmm5
        # b2
        movapd %xmm2, %xmm9
        mulsd .LTWO(%rip), %xmm9
        movapd %xmm1, %xmm8
        subsd %xmm9, %xmm8
        addsd %xmm3, %xmm8
        movapd %xmm1, %xmm10
        subsd %xmm3, %xmm10
        mulsd %xmm8, %xmm8
        mulsd 400(%rsp), %xmm8
        mulsd %xmm10, %xmm10
        mulsd .LQUART(%rip), %xmm10
        addsd %xmm10, %xmm8
        movapd %xmm8, %xmm6
        # b3
        movapd %xmm3, %xmm9
        mulsd .LTWO(%rip), %xmm9
        movapd %xmm2, %xmm8
        subsd %xmm9, %xmm8
        addsd %xmm4, %xmm8
        movapd %xmm2, %xmm10
        mulsd .LTHREE(%rip), %xmm10
        movapd %xmm3, %xmm9
        mulsd .LFOUR(%rip), %xmm9
        subsd %xmm9, %xmm10
        addsd %xmm4, %xmm10
        mulsd %xmm8, %xmm8
        mulsd 400(%rsp), %xmm8
        mulsd %xmm10, %xmm10
        mulsd .LQUART(%rip), %xmm10
        addsd %xmm10, %xmm8
        movapd %xmm8, %xmm7
        # tau and new b's
        movapd %xmm5, %xmm8
        subsd %xmm7, %xmm8
        andpd .LABS(%rip), %xmm8
        movapd %xmm5, %xmm9
        addsd .LE36(%rip), %xmm9
        movapd %xmm8, %xmm5
        divsd %xmm9, %xmm5
        addsd .LONE(%rip), %xmm5
        movapd %xmm6, %xmm9
        addsd .LE36(%rip), %xmm9
        movapd %xmm8, %xmm6
        divsd %xmm9, %xmm6
        addsd .LONE(%rip), %xmm6
        movapd %xmm7, %xmm9
        addsd .LE36(%rip), %xmm9
        movapd %xmm8, %xmm7
        divsd %xmm9, %xmm7
        addsd .LONE(%rip), %xmm7
        # ---- up ----
        movapd %xmm5, %xmm8
        mulsd .LP1(%rip), %xmm8
        movapd %xmm6, %xmm9
        mulsd .LP6(%rip), %xmm9
        movapd %xmm7, %xmm10
        mulsd .LP3(%rip), %xmm10
        movapd %xmm8, %xmm11
        addsd %xmm9, %xmm11
        addsd %xmm10, %xmm11
        movsd .LONE(%rip), %xmm12
        divsd %xmm11, %xmm12
        mulsd %xmm12, %xmm8
        mulsd %xmm12, %xmm9
        mulsd %xmm12, %xmm10
        movapd %xmm0, %xmm11
        mulsd 408(%rsp), %xmm11
        movapd %xmm1, %xmm12
        mulsd 416(%rsp), %xmm12
        addsd %xmm12, %xmm11
        movapd %xmm2, %xmm12
        mulsd 424(%rsp), %xmm12
        addsd %xmm12, %xmm11
        mulsd %xmm11, %xmm8
        movapd %xmm1, %xmm11
        mulsd 432(%rsp), %xmm11
        movapd %xmm2, %xmm12
        mulsd 440(%rsp), %xmm12
        addsd %xmm12, %xmm11
        movapd %xmm3, %xmm12
        mulsd 408(%rsp), %xmm12
        addsd %xmm12, %xmm11
        mulsd %xmm11, %xmm9
        movapd %xmm2, %xmm11
        mulsd 408(%rsp), %xmm11
        movapd %xmm3, %xmm12
        mulsd 440(%rsp), %xmm12
        addsd %xmm12, %xmm11
        movapd %xmm4, %xmm12
        mulsd 432(%rsp), %xmm12
        addsd %xmm12, %xmm11
        mulsd %xmm11, %xmm10
        addsd %xmm9, %xmm8
        addsd %xmm10, %xmm8
        mulsd %xmm15, %xmm8
        movapd %xmm14, %xmm11
        mulsd %xmm2, %xmm11
        addsd %xmm11, %xmm8
        movapd %xmm8, %xmm13
        # ---- um ----
        movapd %xmm5, %xmm8
        mulsd .LP3(%rip), %xmm8
        movapd %xmm6, %xmm9
        mulsd .LP6(%rip), %xmm9
        movapd %xmm7, %xmm10
        mulsd .LP1(%rip), %xmm10
        movapd %xmm8, %xmm11
        addsd %xmm9, %xmm11
        addsd %xmm10, %xmm11
        movsd .LONE(%rip), %xmm12
        divsd %xmm11, %xmm12
        mulsd %xmm12, %xmm8
        mulsd %xmm12, %xmm9
        mulsd %xmm12, %xmm10
        movapd %xmm0, %xmm11
        mulsd 432(%rsp), %xmm11
        movapd %xmm1, %xmm12
        mulsd 440(%rsp), %xmm12
        addsd %xmm12, %xmm11
        movapd %xmm2, %xmm12
        mulsd 408(%rsp), %xmm12
        addsd %xmm12, %xmm11
        mulsd %xmm11, %xmm8
        movapd %xmm1, %xmm11
        mulsd 408(%rsp), %xmm11
        movapd %xmm2, %xmm12
        mulsd 440(%rsp), %xmm12
        addsd %xmm12, %xmm11
        movapd %xmm3, %xmm12
        mulsd 432(%rsp), %xmm12
        addsd %xmm12, %xmm11
        mulsd %xmm11, %xmm9
        movapd %xmm2, %xmm11
        mulsd 424(%rsp), %xmm11
        movapd %xmm3, %xmm12
        mulsd 416(%rsp), %xmm12
        addsd %xmm12, %xmm11
        movapd %xmm4, %xmm12
        mulsd 408(%rsp), %xmm12
        addsd %xmm12, %xmm11
        mulsd %xmm11, %xmm10
        addsd %xmm9, %xmm8
        addsd %xmm10, %xmm8
        mulsd %xmm15, %xmm8
        movapd %xmm14, %xmm11
        mulsd %xmm2, %xmm11
        addsd %xmm11, %xmm8
        # monotonicity check
        movapd %xmm13, %xmm11
        subsd %xmm2, %xmm11
        movapd %xmm2, %xmm12
        subsd %xmm8, %xmm12
        mulsd %xmm12, %xmm11
        xorpd %xmm9, %xmm9
        ucomisd %xmm11, %xmm9
        jb .Lrstore
        movapd %xmm2, %xmm13
        movapd %xmm2, %xmm8
.Lrstore:
        movsd %xmm13, 112(%rsp,%rax)
        movsd %xmm8, 56(%rsp,%rax)
        addq $8, %r10
        addq $8, %rax
        cmpq $56, %rax
        jne .Lrec

        # clamps
        movsd 376(%rsp), %xmm0
        maxsd 112(%rsp), %xmm0
        movsd %xmm0, 112(%rsp)
        movsd 384(%rsp), %xmm0
        maxsd 144(%rsp), %xmm0
        movsd %xmm0, 144(%rsp)
        movsd 376(%rsp), %xmm0
        maxsd 56(%rsp), %xmm0
        movsd %xmm0, 56(%rsp)
        movsd 384(%rsp), %xmm0
        maxsd 88(%rsp), %xmm0
        movsd %xmm0, 88(%rsp)

        testq %rbp, %rbp
        js .Lcopy

        # ---------- riemann ----------
        imulq $40, %rbp, %r11
        addq %rbx, %r11
        movsd 0(%rsp), %xmm0
        movsd 8(%rsp), %xmm1
        movsd 32(%rsp), %xmm2
        movsd 56(%rsp), %xmm3
        movsd 64(%rsp), %xmm4
        movsd 88(%rsp), %xmm5
        movsd 368(%rsp), %xmm6
        xorpd %xmm7, %xmm7
        ucomisd %xmm0, %xmm6
        jbe .Lt1
        ucomisd %xmm7, %xmm0
        ja .Lzero
.Lt1:
        ucomisd %xmm3, %xmm6
        jbe .Lt2
        ucomisd %xmm7, %xmm3
        ja .Lzero
.Lt2:
        ucomisd %xmm2, %xmm6
        jbe .Lt3
        ucomisd %xmm7, %xmm2
        ja .Lzero
.Lt3:
        ucomisd %xmm5, %xmm6
        jbe .Lt4
        ucomisd %xmm7, %xmm5
        ja .Lzero
.Lt4:
        movsd 40(%rsp), %xmm8
        mulsd %xmm2, %xmm8
        divsd %xmm0, %xmm8
        sqrtsd %xmm8, %xmm8
        movsd 96(%rsp), %xmm9
        mulsd %xmm5, %xmm9
        divsd %xmm3, %xmm9
        sqrtsd %xmm9, %xmm9
        movapd %xmm1, %xmm10
        subsd %xmm8, %xmm10
        movapd %xmm4, %xmm11
        subsd %xmm9, %xmm11
        minsd %xmm11, %xmm10
        movapd %xmm1, %xmm11
        addsd %xmm8, %xmm11
        movapd %xmm4, %xmm12
        addsd %xmm9, %xmm12
        maxsd %xmm12, %xmm11

        # left state
        movsd 8(%rsp), %xmm6
        mulsd %xmm6, %xmm6
        movsd 16(%rsp), %xmm7
        mulsd %xmm7, %xmm7
        addsd %xmm7, %xmm6
        movsd 24(%rsp), %xmm7
        mulsd %xmm7, %xmm7
        addsd %xmm7, %xmm6
        movsd %xmm0, 168(%rsp)
        movapd %xmm0, %xmm12
        mulsd 8(%rsp), %xmm12
        movsd %xmm12, 176(%rsp)
        movapd %xmm0, %xmm12
        mulsd 16(%rsp), %xmm12
        movsd %xmm12, 184(%rsp)
        movapd %xmm0, %xmm12
        mulsd 24(%rsp), %xmm12
        movsd %xmm12, 192(%rsp)
        movsd .LHALF(%rip), %xmm12
        mulsd %xmm0, %xmm12
        mulsd %xmm6, %xmm12
        addsd 48(%rsp), %xmm12
        movsd %xmm12, 200(%rsp)
        movapd %xmm0, %xmm13
        mulsd %xmm1, %xmm13
        movsd %xmm13, 248(%rsp)
        movapd %xmm13, %xmm6
        mulsd %xmm1, %xmm6
        addsd %xmm2, %xmm6
        movsd %xmm6, 256(%rsp)
        movapd %xmm13, %xmm6
        mulsd 16(%rsp), %xmm6
        movsd %xmm6, 264(%rsp)
        movapd %xmm13, %xmm6
        mulsd 24(%rsp), %xmm6
        movsd %xmm6, 272(%rsp)
        addsd %xmm2, %xmm12
        mulsd %xmm1, %xmm12
        movsd %xmm12, 280(%rsp)

        # right state
        movsd 64(%rsp), %xmm6
        mulsd %xmm6, %xmm6
        movsd 72(%rsp), %xmm7
        mulsd %xmm7, %xmm7
        addsd %xmm7, %xmm6
        movsd 80(%rsp), %xmm7
        mulsd %xmm7, %xmm7
        addsd %xmm7, %xmm6
        movsd %xmm3, 208(%rsp)
        movapd %xmm3, %xmm12
        mulsd 64(%rsp), %xmm12
        movsd %xmm12, 216(%rsp)
        movapd %xmm3, %xmm12
        mulsd 72(%rsp), %xmm12
        movsd %xmm12, 224(%rsp)
        movapd %xmm3, %xmm12
        mulsd 80(%rsp), %xmm12
        movsd %xmm12, 232(%rsp)
        movsd .LHALF(%rip), %xmm12
        mulsd %xmm3, %xmm12
        mulsd %xmm6, %xmm12
        addsd 104(%rsp), %xmm12
        movsd %xmm12, 240(%rsp)
        movapd %xmm3, %xmm13
        mulsd %xmm4, %xmm13
        movsd %xmm13, 288(%rsp)
        movapd %xmm13, %xmm6
        mulsd %xmm4, %xmm6
        addsd %xmm5, %xmm6
        movsd %xmm6, 296(%rsp)
        movapd %xmm13, %xmm6
        mulsd 72(%rsp), %xmm6
        movsd %xmm6, 304(%rsp)
        movapd %xmm13, %xmm6
        mulsd 80(%rsp), %xmm6
        movsd %xmm6, 312(%rsp)
        addsd %xmm5, %xmm12
        mulsd %xmm4, %xmm12
        movsd %xmm12, 320(%rsp)

        testq %r15, %r15
        jz .Lhllc
        cmpq $0, (%r14,%rbp,8)
        jne .Lhll
        cmpq $0, 8(%r14,%rbp,8)
        je .Lhllc
.Lhll:
        xorpd %xmm7, %xmm7
        ucomisd %xmm7, %xmm10
        ja .LcopyFL
        ucomisd %xmm11, %xmm7
        ja .LcopyFR
        movapd %xmm11, %xmm12
        mulsd %xmm10, %xmm12
        movapd %xmm11, %xmm13
        subsd %xmm10, %xmm13
        xorl %eax, %eax
.Lhllv:
        movsd 248(%rsp,%rax), %xmm6
        mulsd %xmm11, %xmm6
        movsd 288(%rsp,%rax), %xmm8
        mulsd %xmm10, %xmm8
        subsd %xmm8, %xmm6
        movsd 208(%rsp,%rax), %xmm8
        subsd 168(%rsp,%rax), %xmm8
        mulsd %xmm12, %xmm8
        addsd %xmm8, %xmm6
        divsd %xmm13, %xmm6
        movsd %xmm6, (%r11,%rax)
        addq $8, %rax
        cmpq $40, %rax
        jne .Lhllv
        jmp .Lvisc

.Lhllc:
        xorpd %xmm7, %xmm7
        ucomisd %xmm7, %xmm10
        jae .LcopyFL
        movapd %xmm10, %xmm12
        subsd %xmm1, %xmm12          # nL
        movapd %xmm11, %xmm13
        subsd %xmm4, %xmm13          # nR
        movapd %xmm3, %xmm6
        mulsd %xmm4, %xmm6
        mulsd %xmm13, %xmm6
        movapd %xmm0, %xmm8
        mulsd %xmm1, %xmm8
        mulsd %xmm12, %xmm8
        subsd %xmm8, %xmm6
        addsd %xmm2, %xmm6
        subsd %xmm5, %xmm6
        movapd %xmm3, %xmm8
        mulsd %xmm13, %xmm8
        movapd %xmm0, %xmm9
        mulsd %xmm12, %xmm9
        subsd %xmm9, %xmm8
        divsd %xmm8, %xmm6           # qs
        movapd %xmm0, %xmm9
        mulsd %xmm12, %xmm9
        movapd %xmm6, %xmm8
        subsd %xmm1, %xmm8
        mulsd %xmm8, %xmm9
        addsd %xmm2, %xmm9           # ps
        ucomisd %xmm7, %xmm6
        jae .Lhleft
        ucomisd %xmm7, %xmm11
        jae .Lhright
        jmp .LcopyFR
.Lhleft:
        movapd %xmm10, %xmm14
        movapd %xmm10, %xmm13
        subsd %xmm6, %xmm13
        movapd %xmm2, %xmm15
        movapd %xmm1, %xmm8
        leaq 168(%rsp), %rsi
        leaq 248(%rsp), %rdi
        jmp .Lhcommon
.Lhright:
        movapd %xmm11, %xmm14
        movapd %xmm13, %xmm12
        movapd %xmm11, %xmm13
        subsd %xmm6, %xmm13
        movapd %xmm5, %xmm15
        movapd %xmm4, %xmm8
        leaq 208(%rsp), %rsi
        leaq 288(%rsp), %rdi
.Lhcommon:
        movsd (%rsi), %xmm0
        mulsd %xmm12, %xmm0
        divsd %xmm13, %xmm0
        movsd %xmm0, 328(%rsp)
        movapd %xmm0, %xmm1
        mulsd %xmm6, %xmm1
        movsd %xmm1, 336(%rsp)
        movsd 16(%rsi), %xmm0
        mulsd %xmm12, %xmm0
        divsd %xmm13, %xmm0
        movsd %xmm0, 344(%rsp)
        movsd 24(%rsi), %xmm0
        mulsd %xmm12, %xmm0
        divsd %xmm13, %xmm0
        movsd %xmm0, 352(%rsp)
        movsd 32(%rsi), %xmm0
        mulsd %xmm12, %xmm0
        divsd %xmm13, %xmm0
        movapd %xmm9, %xmm2
        mulsd %xmm6, %xmm2
        movapd %xmm15, %xmm3
        mulsd %xmm8, %xmm3
        subsd %xmm3, %xmm2
        divsd %xmm13, %xmm2
        addsd %xmm2, %xmm0
        movsd %xmm0, 360(%rsp)
        xorl %eax, %eax
.Lhcv:
        movsd 328(%rsp,%rax), %xmm0
        subsd (%rsi,%rax), %xmm0
        mulsd %xmm14, %xmm0
        addsd (%rdi,%rax), %xmm0
        movsd %xmm0, (%r11,%rax)
        addq $8, %rax
        cmpq $40, %rax
        jne .Lhcv
        jmp .Lvisc

.LcopyFL:
        movupd 248(%rsp), %xmm6
        movupd %xmm6, (%r11)
        movupd 264(%rsp), %xmm6
        movupd %xmm6, 16(%r11)
        movsd 280(%rsp), %xmm6
        movsd %xmm6, 32(%r11)
        jmp .Lvisc
.LcopyFR:
        movupd 288(%rsp), %xmm6
        movupd %xmm6, (%r11)
        movupd 304(%rsp), %xmm6
        movupd %xmm6, 16(%r11)
        movsd 320(%rsp), %xmm6
        movsd %xmm6, 32(%r11)
        jmp .Lvisc
.Lzero:
        xorpd %xmm6, %xmm6
        movupd %xmm6, (%r11)
        movupd %xmm6, 16(%r11)
        movsd %xmm6, 32(%r11)

        # ---------- artificial viscosity ----------
.Lvisc:
        movsd 8(%r9), %xmm0
        subsd -48(%r9), %xmm0
        xorpd .LSIGN(%rip), %xmm0
        xorpd %xmm1, %xmm1
        maxsd %xmm1, %xmm0
        mulsd 392(%rsp), %xmm0       # avisc
        # ea
        movsd -48(%r9), %xmm1
        mulsd %xmm1, %xmm1
        movsd -40(%r9), %xmm2
        mulsd %xmm2, %xmm2
        addsd %xmm2, %xmm1
        movsd -32(%r9), %xmm2
        mulsd %xmm2, %xmm2
        addsd %xmm2, %xmm1
        movsd -56(%r9), %xmm2
        mulsd .LHALF(%rip), %xmm2
        mulsd %xmm1, %xmm2
        addsd -8(%r9), %xmm2
        # eb
        movsd 8(%r9), %xmm1
        mulsd %xmm1, %xmm1
        movsd 16(%r9), %xmm3
        mulsd %xmm3, %xmm3
        addsd %xmm3, %xmm1
        movsd 24(%r9), %xmm3
        mulsd %xmm3, %xmm3
        addsd %xmm3, %xmm1
        movsd (%r9), %xmm3
        mulsd .LHALF(%rip), %xmm3
        mulsd %xmm1, %xmm3
        addsd 48(%r9), %xmm3
        # F0
        movsd -56(%r9), %xmm4
        subsd (%r9), %xmm4
        mulsd %xmm0, %xmm4
        addsd (%r11), %xmm4
        movsd %xmm4, (%r11)
        # F1
        movsd -56(%r9), %xmm4
        mulsd -48(%r9), %xmm4
        movsd (%r9), %xmm5
        mulsd 8(%r9), %xmm5
        subsd %xmm5, %xmm4
        mulsd %xmm0, %xmm4
        addsd 8(%r11), %xmm4
        movsd %xmm4, 8(%r11)
        # F2
        movsd -56(%r9), %xmm4
        mulsd -40(%r9), %xmm4
        movsd (%r9), %xmm5
        mulsd 16(%r9), %xmm5
        subsd %xmm5, %xmm4
        mulsd %xmm0, %xmm4
        addsd 16(%r11), %xmm4
        movsd %xmm4, 16(%r11)
        # F3
        movsd -56(%r9), %xmm4
        mulsd -32(%r9), %xmm4
        movsd (%r9), %xmm5
        mulsd 24(%r9), %xmm5
        subsd %xmm5, %xmm4
        mulsd %xmm0, %xmm4
        addsd 24(%r11), %xmm4
        movsd %xmm4, 24(%r11)
        # F4
        subsd %xmm3, %xmm2
        mulsd %xmm0, %xmm2
        addsd 32(%r11), %xmm2
        movsd %xmm2, 32(%r11)

.Lcopy:
        movupd 112(%rsp), %xmm0
        movupd %xmm0, 0(%rsp)
        movupd 128(%rsp), %xmm0
        movupd %xmm0, 16(%rsp)
        movupd 144(%rsp), %xmm0
        movupd %xmm0, 32(%rsp)
        movsd 160(%rsp), %xmm0
        movsd %xmm0, 48(%rsp)

        incq %rbp
        cmpq %r12, %rbp
        jle .Lloop

        addq $472, %rsp
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        popq %rbp
        ret
        .size spark_faceflux, .-spark_faceflux
        .section .note.GNU-stack,"",@progbits
