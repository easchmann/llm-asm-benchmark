    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $440, %rsp
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8, %rbx
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movq $-1, %rbp

.Lmain:
    # ---------------- flattening ----------------
    imulq $56, %rbp, %rax
    leaq 168(%r13,%rax), %rax
    movsd .LONE(%rip), %xmm8
    movl $3, %ecx
.Lflat:
    movsd 88(%rax), %xmm0
    subsd -24(%rax), %xmm0
    andpd .LABS(%rip), %xmm0
    movsd 144(%rax), %xmm1
    subsd -80(%rax), %xmm1
    andpd .LABS(%rip), %xmm1
    maxsd .LE99(%rip), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd 40(%rax), %xmm3
    mulsd 32(%rax), %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd .L085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd .L01D(%rip), %xmm5
    minsd .LONE(%rip), %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    movsd -48(%rax), %xmm6
    ucomisd 64(%rax), %xmm6
    jbe .Lf_one
    movsd .L075(%rip), %xmm7
    subsd %xmm4, %xmm7
    mulsd .LTWO(%rip), %xmm7
    minsd .LONE(%rip), %xmm7
    maxsd %xmm7, %xmm5
    jmp .Lf_m
.Lf_one:
    movsd .LONE(%rip), %xmm5
.Lf_m:
    minsd %xmm5, %xmm8
    addq $56, %rax
    decl %ecx
    jnz .Lflat
    movsd %xmm8, 224(%rsp)

    # ---------------- reconstruct ----------------
    imulq $56, %rbp, %rax
    leaq 224(%r13,%rax), %rax
    xorl %ecx, %ecx
.Lrec:
    movsd -112(%rax), %xmm0
    movsd -56(%rax), %xmm1
    movsd (%rax), %xmm2
    movsd 56(%rax), %xmm3
    movsd 112(%rax), %xmm4
    # b1
    movapd %xmm1, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    movapd %xmm1, %xmm5
    mulsd .LFOUR(%rip), %xmm5
    movapd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    movapd %xmm2, %xmm5
    mulsd .LTHREE(%rip), %xmm5
    addsd %xmm5, %xmm7
    mulsd %xmm6, %xmm6
    mulsd .L1312(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd .LQ(%rip), %xmm7
    addsd %xmm7, %xmm6
    # b2
    movapd %xmm2, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movapd %xmm1, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm3, %xmm8
    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm8, %xmm8
    mulsd .L1312(%rip), %xmm8
    mulsd %xmm7, %xmm7
    mulsd .LQ(%rip), %xmm7
    addsd %xmm7, %xmm8
    # b3
    movapd %xmm3, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movapd %xmm2, %xmm9
    subsd %xmm5, %xmm9
    addsd %xmm4, %xmm9
    movapd %xmm2, %xmm7
    mulsd .LTHREE(%rip), %xmm7
    movapd %xmm3, %xmm5
    mulsd .LFOUR(%rip), %xmm5
    subsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm9, %xmm9
    mulsd .L1312(%rip), %xmm9
    mulsd %xmm7, %xmm7
    mulsd .LQ(%rip), %xmm7
    addsd %xmm7, %xmm9
    # tau
    movapd %xmm6, %xmm10
    subsd %xmm9, %xmm10
    andpd .LABS(%rip), %xmm10
    addsd .LEPS(%rip), %xmm6
    movapd %xmm10, %xmm5
    divsd %xmm6, %xmm5
    movsd .LONE(%rip), %xmm6
    addsd %xmm5, %xmm6
    addsd .LEPS(%rip), %xmm8
    movapd %xmm10, %xmm5
    divsd %xmm8, %xmm5
    movsd .LONE(%rip), %xmm8
    addsd %xmm5, %xmm8
    addsd .LEPS(%rip), %xmm9
    movapd %xmm10, %xmm5
    divsd %xmm9, %xmm5
    movsd .LONE(%rip), %xmm9
    addsd %xmm5, %xmm9
    # up weights
    movsd .LC01(%rip), %xmm11
    mulsd %xmm6, %xmm11
    movsd .LC06(%rip), %xmm12
    mulsd %xmm8, %xmm12
    movsd .LC03(%rip), %xmm13
    mulsd %xmm9, %xmm13
    movapd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    movsd .LONE(%rip), %xmm15
    divsd %xmm14, %xmm15
    mulsd %xmm15, %xmm11
    mulsd %xmm15, %xmm12
    mulsd %xmm15, %xmm13
    # A
    movsd .LC26(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .LCM76(%rip), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    movsd .LC116(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm11
    # B
    movsd .LCM16(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd .LC56(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd .LC26(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm12
    # C
    movsd .LC26(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .LC56(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm5
    movsd .LCM16(%rip), %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm13
    addsd %xmm12, %xmm11
    addsd %xmm13, %xmm11
    mulsd 224(%rsp), %xmm11
    movsd .LONE(%rip), %xmm5
    subsd 224(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm11
    # um weights
    movsd .LC03(%rip), %xmm12
    mulsd %xmm6, %xmm12
    movsd .LC06(%rip), %xmm13
    mulsd %xmm8, %xmm13
    movsd .LC01(%rip), %xmm14
    mulsd %xmm9, %xmm14
    movapd %xmm12, %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm14, %xmm15
    movsd .LONE(%rip), %xmm5
    divsd %xmm15, %xmm5
    mulsd %xmm5, %xmm12
    mulsd %xmm5, %xmm13
    mulsd %xmm5, %xmm14
    # A'
    movsd .LCM16(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .LC56(%rip), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    movsd .LC26(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm12
    # B'
    movsd .LC26(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd .LC56(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd .LCM16(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm13
    # C'
    movsd .LC116(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .LCM76(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm5
    movsd .LC26(%rip), %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm14
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12
    mulsd 224(%rsp), %xmm12
    movsd .LONE(%rip), %xmm5
    subsd 224(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm12
    # monotonicity check
    movapd %xmm11, %xmm5
    subsd %xmm2, %xmm5
    movapd %xmm2, %xmm7
    subsd %xmm12, %xmm7
    mulsd %xmm7, %xmm5
    xorpd %xmm7, %xmm7
    ucomisd %xmm5, %xmm7
    jb .Lrec_store
    movapd %xmm2, %xmm11
    movapd %xmm2, %xmm12
.Lrec_store:
    movsd %xmm11, 160(%rsp,%rcx,8)
    movsd %xmm12, 96(%rsp,%rcx,8)
    addq $8, %rax
    incq %rcx
    cmpq $7, %rcx
    jl .Lrec
    # clamps
    movsd 8(%rsp), %xmm0
    maxsd 160(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 16(%rsp), %xmm0
    maxsd 192(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    movsd 8(%rsp), %xmm0
    maxsd 96(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 16(%rsp), %xmm0
    maxsd 128(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)

    testq %rbp, %rbp
    js .Lskip

    # ---------------- riemann ----------------
    xorl %r11d, %r11d
    testq %r15, %r15
    jz .Lhll_done
    movq (%r14,%rbp,8), %rax
    orq 8(%r14,%rbp,8), %rax
    setnz %r11b
.Lhll_done:
    imulq $40, %rbp, %r10
    addq %rbx, %r10

    movsd 32(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    movsd 96(%rsp), %xmm3
    movsd 104(%rsp), %xmm4
    movsd 128(%rsp), %xmm5
    movsd 0(%rsp), %xmm15
    xorpd %xmm14, %xmm14

    ucomisd %xmm0, %xmm15
    jbe .Lt1
    ucomisd %xmm14, %xmm0
    ja .Lzero
.Lt1:
    ucomisd %xmm3, %xmm15
    jbe .Lt2
    ucomisd %xmm14, %xmm3
    ja .Lzero
.Lt2:
    ucomisd %xmm2, %xmm15
    jbe .Lt3
    ucomisd %xmm14, %xmm2
    ja .Lzero
.Lt3:
    ucomisd %xmm5, %xmm15
    jbe .Lt4
    ucomisd %xmm14, %xmm5
    ja .Lzero
.Lt4:
    movsd 72(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    divsd %xmm0, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd 136(%rsp), %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm3, %xmm7
    sqrtsd %xmm7, %xmm7
    movapd %xmm1, %xmm8
    subsd %xmm6, %xmm8
    movapd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    minsd %xmm9, %xmm8
    movapd %xmm1, %xmm9
    addsd %xmm6, %xmm9
    movapd %xmm4, %xmm10
    addsd %xmm7, %xmm10
    maxsd %xmm10, %xmm9

.macro STATE s, u, f
    movsd \s+8(%rsp), %xmm6
    movsd \s+16(%rsp), %xmm7
    movsd \s+24(%rsp), %xmm10
    movapd %xmm6, %xmm11
    mulsd %xmm6, %xmm11
    movapd %xmm7, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm11
    movapd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd \s(%rsp), %xmm12
    movsd %xmm12, \u(%rsp)
    movapd %xmm12, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm13, \u+8(%rsp)
    movapd %xmm12, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm13, \u+16(%rsp)
    movapd %xmm12, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm13, \u+24(%rsp)
    movsd .LHALF(%rip), %xmm13
    mulsd %xmm12, %xmm13
    mulsd %xmm11, %xmm13
    addsd \s+48(%rsp), %xmm13
    movsd %xmm13, \u+32(%rsp)
    mulsd %xmm6, %xmm12
    movsd %xmm12, \f(%rsp)
    movapd %xmm12, %xmm11
    mulsd %xmm6, %xmm11
    addsd \s+32(%rsp), %xmm11
    movsd %xmm11, \f+8(%rsp)
    movapd %xmm12, %xmm11
    mulsd %xmm7, %xmm11
    movsd %xmm11, \f+16(%rsp)
    movapd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, \f+24(%rsp)
    addsd \s+32(%rsp), %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm13, \f+32(%rsp)
.endm

    STATE 32, 232, 312
    STATE 96, 272, 352

    testq %r11, %r11
    jz .Lhllc
    # HLL
    ucomisd %xmm14, %xmm8
    ja .LcopyFL
    ucomisd %xmm9, %xmm14
    ja .LcopyFR
    movapd %xmm9, %xmm10
    subsd %xmm8, %xmm10
    movapd %xmm9, %xmm11
    mulsd %xmm8, %xmm11
    xorl %ecx, %ecx
.Lhll_loop:
    movsd 312(%rsp,%rcx,8), %xmm12
    mulsd %xmm9, %xmm12
    movsd 352(%rsp,%rcx,8), %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm12
    movsd 272(%rsp,%rcx,8), %xmm13
    subsd 232(%rsp,%rcx,8), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    divsd %xmm10, %xmm12
    movsd %xmm12, (%r10,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhll_loop
    jmp .Lvisc

.Lhllc:
    ucomisd %xmm14, %xmm8
    jae .LcopyFL
    movapd %xmm9, %xmm10
    subsd %xmm4, %xmm10
    movapd %xmm8, %xmm11
    subsd %xmm1, %xmm11
    movapd %xmm3, %xmm12
    mulsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    movapd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm2, %xmm12
    subsd %xmm5, %xmm12
    movapd %xmm3, %xmm13
    mulsd %xmm10, %xmm13
    movapd %xmm0, %xmm6
    mulsd %xmm11, %xmm6
    subsd %xmm6, %xmm13
    divsd %xmm13, %xmm12
    movapd %xmm12, %xmm6
    subsd %xmm1, %xmm6
    movapd %xmm0, %xmm7
    mulsd %xmm11, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm2, %xmm7
    movapd %xmm7, %xmm13
    mulsd %xmm12, %xmm13
    ucomisd %xmm14, %xmm12
    jae .Lleft
    ucomisd %xmm14, %xmm9
    jae .Lright
    jmp .LcopyFR
.Lleft:
    movapd %xmm2, %xmm5
    mulsd %xmm1, %xmm5
    movapd %xmm13, %xmm2
    subsd %xmm5, %xmm2
    movapd %xmm8, %xmm6
    movapd %xmm11, %xmm0
    movapd %xmm8, %xmm1
    subsd %xmm12, %xmm1
    leaq 232(%rsp), %rsi
    leaq 312(%rsp), %rdi
    jmp .Lstar
.Lright:
    movapd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    movapd %xmm13, %xmm2
    subsd %xmm3, %xmm2
    movapd %xmm9, %xmm6
    movapd %xmm10, %xmm0
    movapd %xmm9, %xmm1
    subsd %xmm12, %xmm1
    leaq 272(%rsp), %rsi
    leaq 352(%rsp), %rdi
.Lstar:
    movsd (%rsi), %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movapd %xmm3, %xmm4
    mulsd %xmm12, %xmm4
    movsd 16(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm1, %xmm5
    movsd 24(%rsi), %xmm8
    mulsd %xmm0, %xmm8
    divsd %xmm1, %xmm8
    movsd 32(%rsi), %xmm9
    mulsd %xmm0, %xmm9
    divsd %xmm1, %xmm9
    movapd %xmm2, %xmm10
    divsd %xmm1, %xmm10
    addsd %xmm10, %xmm9

.macro HOUT us, k
    movapd \us, %xmm7
    subsd \k(%rsi), %xmm7
    mulsd %xmm6, %xmm7
    addsd \k(%rdi), %xmm7
    movsd %xmm7, \k(%r10)
.endm
    HOUT %xmm3, 0
    HOUT %xmm4, 8
    HOUT %xmm5, 16
    HOUT %xmm8, 24
    HOUT %xmm9, 32
    jmp .Lvisc

.LcopyFL:
    movsd 312(%rsp), %xmm0
    movsd %xmm0, (%r10)
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd 344(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .Lvisc
.LcopyFR:
    movsd 352(%rsp), %xmm0
    movsd %xmm0, (%r10)
    movsd 360(%rsp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd 368(%rsp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd 376(%rsp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd 384(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .Lvisc
.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10)
    movsd %xmm0, 8(%r10)
    movsd %xmm0, 16(%r10)
    movsd %xmm0, 24(%r10)
    movsd %xmm0, 32(%r10)

    # ---------------- artificial viscosity ----------------
.Lvisc:
    imulq $56, %rbp, %rax
    leaq 168(%r13,%rax), %rax
    leaq 56(%rax), %rdx
    movsd 8(%rax), %xmm0
    subsd 8(%rdx), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd 24(%rsp), %xmm0
    # F0
    movsd (%rax), %xmm1
    subsd (%rdx), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r10), %xmm1
    movsd %xmm1, (%r10)
    # F1..F3
    movsd (%rax), %xmm1
    mulsd 8(%rax), %xmm1
    movsd (%rdx), %xmm2
    mulsd 8(%rdx), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 8(%r10), %xmm1
    movsd %xmm1, 8(%r10)
    movsd (%rax), %xmm1
    mulsd 16(%rax), %xmm1
    movsd (%rdx), %xmm2
    mulsd 16(%rdx), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 16(%r10), %xmm1
    movsd %xmm1, 16(%r10)
    movsd (%rax), %xmm1
    mulsd 24(%rax), %xmm1
    movsd (%rdx), %xmm2
    mulsd 24(%rdx), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 24(%r10), %xmm1
    movsd %xmm1, 24(%r10)
    # ea
    movsd 8(%rax), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rax), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rax), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd (%rax), %xmm3
    mulsd .LHALF(%rip), %xmm3
    mulsd %xmm1, %xmm3
    addsd 48(%rax), %xmm3
    # eb
    movsd 8(%rdx), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd (%rdx), %xmm4
    mulsd .LHALF(%rip), %xmm4
    mulsd %xmm1, %xmm4
    addsd 48(%rdx), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    addsd 32(%r10), %xmm3
    movsd %xmm3, 32(%r10)

.Lskip:
    movups 160(%rsp), %xmm0
    movups %xmm0, 32(%rsp)
    movups 176(%rsp), %xmm0
    movups %xmm0, 48(%rsp)
    movups 192(%rsp), %xmm0
    movups %xmm0, 64(%rsp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 80(%rsp)

    incq %rbp
    cmpq %r12, %rbp
    jle .Lmain

    addq $440, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LONE:   .double 1.0
.LTWO:   .double 2.0
.LTHREE: .double 3.0
.LFOUR:  .double 4.0
.LHALF:  .double 0.5
.LQ:     .double 0.25
.L1312:  .quad 0x3FF1555555555555
.LEPS:   .double 1e-36
.LE99:   .double 1e-99
.L085:   .double 0.85
.L075:   .double 0.75
.L01D:   .quad 0x3FB9999999999998
.LC01:   .double 0.1
.LC06:   .double 0.6
.LC03:   .double 0.3
.LC26:   .quad 0x3FD5555555555555
.LCM76:  .quad 0xBFF2AAAAAAAAAAAB
.LC116:  .quad 0x3FFD555555555555
.LCM16:  .quad 0xBFC5555555555555
.LC56:   .quad 0x3FEAAAAAAAAAAAAB

    .section .note.GNU-stack,"",@progbits
