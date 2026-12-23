    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# Stack layout (offsets from %rsp)
#   0 prevp[7]   56 qm[7]   112 qp[7]   168 tiny   176 smalldens
#   184 smallpres  192 cvisc  200 flattening f  208 UL  248 UR
#   288 FL  328 FR  408..456 constants K0..K6  464 (1-f)

.macro STATE src, u, f
    movsd \src+0(%rsp), %xmm0
    movsd \src+8(%rsp), %xmm1
    movsd \src+16(%rsp), %xmm2
    movsd \src+24(%rsp), %xmm3
    movsd \src+32(%rsp), %xmm4
    movapd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm0, \u+0(%rsp)
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, \u+8(%rsp)
    movapd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, \u+16(%rsp)
    movapd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, \u+24(%rsp)
    movsd c_half(%rip), %xmm6
    mulsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    addsd \src+48(%rsp), %xmm6
    movsd %xmm6, \u+32(%rsp)
    movapd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, \f+0(%rsp)
    movapd %xmm7, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, \f+8(%rsp)
    movapd %xmm7, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, \f+16(%rsp)
    movapd %xmm7, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, \f+24(%rsp)
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, \f+32(%rsp)
.endm

.macro STAR S, U, FF, n, pk, uk
    movapd \S, %xmm0
    subsd %xmm10, %xmm0
    movsd \U+0(%rsp), %xmm1
    mulsd \n, %xmm1
    divsd %xmm0, %xmm1
    movapd %xmm1, %xmm2
    mulsd %xmm10, %xmm2
    movsd \U+16(%rsp), %xmm3
    mulsd \n, %xmm3
    divsd %xmm0, %xmm3
    movsd \U+24(%rsp), %xmm4
    mulsd \n, %xmm4
    divsd %xmm0, %xmm4
    movsd \U+32(%rsp), %xmm5
    mulsd \n, %xmm5
    divsd %xmm0, %xmm5
    movapd %xmm13, %xmm6
    mulsd %xmm10, %xmm6
    movsd \pk(%rsp), %xmm7
    mulsd \uk(%rsp), %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm1, %xmm6
    subsd \U+0(%rsp), %xmm6
    mulsd \S, %xmm6
    addsd \FF+0(%rsp), %xmm6
    movsd %xmm6, 0(%rdx)
    movapd %xmm2, %xmm6
    subsd \U+8(%rsp), %xmm6
    mulsd \S, %xmm6
    addsd \FF+8(%rsp), %xmm6
    movsd %xmm6, 8(%rdx)
    movapd %xmm3, %xmm6
    subsd \U+16(%rsp), %xmm6
    mulsd \S, %xmm6
    addsd \FF+16(%rsp), %xmm6
    movsd %xmm6, 16(%rdx)
    movapd %xmm4, %xmm6
    subsd \U+24(%rsp), %xmm6
    mulsd \S, %xmm6
    addsd \FF+24(%rsp), %xmm6
    movsd %xmm6, 24(%rdx)
    movapd %xmm5, %xmm6
    subsd \U+32(%rsp), %xmm6
    mulsd \S, %xmm6
    addsd \FF+32(%rsp), %xmm6
    movsd %xmm6, 32(%rdx)
.endm

.macro VISC k
    movsd 0(%rsi), %xmm0
    mulsd 8*\k(%rsi), %xmm0
    movsd 0(%rdi), %xmm1
    mulsd 8*\k(%rdi), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    addsd 8*\k(%rdx), %xmm0
    movsd %xmm0, 8*\k(%rdx)
.endm

.macro BFIX r
    movapd \r, %xmm5
    addsd c_eps(%rip), %xmm5
    movapd %xmm13, %xmm14
    divsd %xmm5, %xmm14
    addsd c_one(%rip), %xmm14
    movapd %xmm14, \r
.endm

spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $520, %rsp
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8, %rbp
    movsd %xmm0, 168(%rsp)
    movsd %xmm1, 176(%rsp)
    movsd %xmm2, 184(%rsp)
    movsd %xmm3, 192(%rsp)
    # constants
    movsd c_13(%rip), %xmm0
    divsd c_12(%rip), %xmm0
    movsd %xmm0, 408(%rsp)
    movsd c_two(%rip), %xmm0
    divsd c_6(%rip), %xmm0
    movsd %xmm0, 416(%rsp)
    movsd c_7(%rip), %xmm0
    divsd c_6(%rip), %xmm0
    movsd c_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 424(%rsp)
    movsd c_11(%rip), %xmm0
    divsd c_6(%rip), %xmm0
    movsd %xmm0, 432(%rsp)
    movsd c_one(%rip), %xmm0
    divsd c_6(%rip), %xmm0
    movsd c_zero(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 440(%rsp)
    movsd c_5(%rip), %xmm0
    divsd c_6(%rip), %xmm0
    movsd %xmm0, 448(%rsp)
    movsd c_085(%rip), %xmm0
    subsd c_075(%rip), %xmm0
    movsd %xmm0, 456(%rsp)

    movq $-1, %rbx
.Lmain:
    leaq 4(%rbx), %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %rdi
    # ---- flattening ----
    leaq -56(%rdi), %r10
    movl $3, %r11d
    movsd c_one(%rip), %xmm14
.Lflat:
    movsd 88(%r10), %xmm0
    subsd -24(%r10), %xmm0
    andpd absmask(%rip), %xmm0
    movsd 144(%r10), %xmm1
    subsd -80(%r10), %xmm1
    andpd absmask(%rip), %xmm1
    maxsd c_tiny99(%rip), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd 40(%r10), %xmm3
    mulsd 32(%r10), %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd c_085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd 456(%rsp), %xmm5
    minsd c_one(%rip), %xmm5
    maxsd c_zero(%rip), %xmm5
    movsd 64(%r10), %xmm6
    ucomisd -48(%r10), %xmm6
    jb .Lflat_fz
    movsd c_one(%rip), %xmm5
    jmp .Lflat_m
.Lflat_fz:
    movsd c_075(%rip), %xmm6
    subsd %xmm4, %xmm6
    divsd c_half(%rip), %xmm6
    minsd c_one(%rip), %xmm6
    maxsd %xmm6, %xmm5
.Lflat_m:
    minsd %xmm5, %xmm14
    addq $56, %r10
    decl %r11d
    jnz .Lflat
    movsd %xmm14, 200(%rsp)
    movsd c_one(%rip), %xmm0
    subsd %xmm14, %xmm0
    movsd %xmm0, 464(%rsp)

    # ---- reconstruct ----
    xorl %r9d, %r9d
.Lrec:
    movsd -112(%rdi,%r9), %xmm0
    movsd -56(%rdi,%r9), %xmm1
    movsd (%rdi,%r9), %xmm2
    movsd 56(%rdi,%r9), %xmm3
    movsd 112(%rdi,%r9), %xmm4
    # b1
    movsd c_two(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd 408(%rsp), %xmm6
    movsd c_four(%rip), %xmm7
    mulsd %xmm1, %xmm7
    movapd %xmm0, %xmm8
    subsd %xmm7, %xmm8
    movsd c_three(%rip), %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm6
    movapd %xmm6, %xmm10
    # b2
    movsd c_two(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movapd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd 408(%rsp), %xmm6
    movapd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm6
    movapd %xmm6, %xmm11
    # b3
    movsd c_two(%rip), %xmm5
    mulsd %xmm3, %xmm5
    movapd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd 408(%rsp), %xmm6
    movsd c_three(%rip), %xmm8
    mulsd %xmm2, %xmm8
    movsd c_four(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm6
    movapd %xmm6, %xmm12
    # tau
    movapd %xmm10, %xmm13
    subsd %xmm12, %xmm13
    andpd absmask(%rip), %xmm13
    BFIX %xmm10
    BFIX %xmm11
    BFIX %xmm12
    # up
    movsd c_01(%rip), %xmm5
    mulsd %xmm10, %xmm5
    movsd c_06(%rip), %xmm6
    mulsd %xmm11, %xmm6
    movsd c_03(%rip), %xmm7
    mulsd %xmm12, %xmm7
    movapd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd c_one(%rip), %xmm9
    divsd %xmm8, %xmm9
    mulsd %xmm9, %xmm5
    mulsd %xmm9, %xmm6
    mulsd %xmm9, %xmm7
    movsd 416(%rsp), %xmm8
    mulsd %xmm0, %xmm8
    movsd 424(%rsp), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm8
    movsd 432(%rsp), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm8
    mulsd %xmm8, %xmm5
    movsd 440(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd 448(%rsp), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm8
    movsd 416(%rsp), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm8
    mulsd %xmm8, %xmm6
    movsd 416(%rsp), %xmm8
    mulsd %xmm2, %xmm8
    movsd 448(%rsp), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm8
    movsd 440(%rsp), %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    mulsd 200(%rsp), %xmm5
    movsd 464(%rsp), %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm5
    movapd %xmm5, %xmm14
    # um
    movsd c_03(%rip), %xmm5
    mulsd %xmm10, %xmm5
    movsd c_06(%rip), %xmm6
    mulsd %xmm11, %xmm6
    movsd c_01(%rip), %xmm7
    mulsd %xmm12, %xmm7
    movapd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd c_one(%rip), %xmm9
    divsd %xmm8, %xmm9
    mulsd %xmm9, %xmm5
    mulsd %xmm9, %xmm6
    mulsd %xmm9, %xmm7
    movsd 440(%rsp), %xmm8
    mulsd %xmm0, %xmm8
    movsd 448(%rsp), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm8
    movsd 416(%rsp), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm8
    mulsd %xmm8, %xmm5
    movsd 416(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd 448(%rsp), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm8
    movsd 440(%rsp), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm8
    mulsd %xmm8, %xmm6
    movsd 432(%rsp), %xmm8
    mulsd %xmm2, %xmm8
    movsd 424(%rsp), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm8
    movsd 416(%rsp), %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    mulsd 200(%rsp), %xmm5
    movsd 464(%rsp), %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm5
    # monotonicity
    movapd %xmm14, %xmm8
    subsd %xmm2, %xmm8
    movapd %xmm2, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm9, %xmm8
    xorpd %xmm13, %xmm13
    ucomisd %xmm8, %xmm13
    jb .Lrec_store
    movapd %xmm2, %xmm14
    movapd %xmm2, %xmm5
.Lrec_store:
    movsd %xmm14, 112(%rsp,%r9)
    movsd %xmm5, 56(%rsp,%r9)
    addq $8, %r9
    cmpq $56, %r9
    jb .Lrec
    # clamps
    movsd 112(%rsp), %xmm0
    maxsd 176(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)
    movsd 144(%rsp), %xmm0
    maxsd 184(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 56(%rsp), %xmm0
    maxsd 176(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 88(%rsp), %xmm0
    maxsd 184(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)

    testq %rbx, %rbx
    js .Lnoflux

    # ---- riemann ----
    leaq (%rbx,%rbx,4), %rdx
    leaq (%rbp,%rdx,8), %rdx
    xorl %r9d, %r9d
    testq %r15, %r15
    jz .Lhll_done
    movq (%r14,%rbx,8), %rax
    orq 8(%r14,%rbx,8), %rax
    testq %rax, %rax
    setnz %r9b
.Lhll_done:
    movsd 168(%rsp), %xmm15
    ucomisd 0(%rsp), %xmm15
    ja .Lzero
    ucomisd 56(%rsp), %xmm15
    ja .Lzero
    ucomisd 32(%rsp), %xmm15
    ja .Lzero
    ucomisd 88(%rsp), %xmm15
    ja .Lzero
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    divsd 56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd 8(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movapd %xmm2, %xmm8
    subsd %xmm0, %xmm8
    movapd %xmm3, %xmm4
    subsd %xmm1, %xmm4
    minsd %xmm4, %xmm8
    movapd %xmm2, %xmm9
    addsd %xmm0, %xmm9
    movapd %xmm3, %xmm5
    addsd %xmm1, %xmm5
    maxsd %xmm5, %xmm9
    STATE 0, 208, 288
    STATE 56, 248, 328
    xorpd %xmm15, %xmm15
    testq %r9, %r9
    jz .Lnohll
    ucomisd %xmm15, %xmm8
    ja .Lcopy_FL
    ucomisd %xmm9, %xmm15
    ja .Lcopy_FR
    movapd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movapd %xmm9, %xmm11
    subsd %xmm8, %xmm11
    xorl %r10d, %r10d
.Lhll_loop:
    movsd 288(%rsp,%r10), %xmm0
    mulsd %xmm9, %xmm0
    movsd 328(%rsp,%r10), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 248(%rsp,%r10), %xmm2
    subsd 208(%rsp,%r10), %xmm2
    mulsd %xmm10, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, (%rdx,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lhll_loop
    jmp .Lvisc
.Lnohll:
    ucomisd %xmm15, %xmm8
    jae .Lcopy_FL
    movapd %xmm9, %xmm1
    subsd 64(%rsp), %xmm1
    movapd %xmm8, %xmm2
    subsd 8(%rsp), %xmm2
    movsd 56(%rsp), %xmm3
    mulsd 64(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    movsd 0(%rsp), %xmm4
    mulsd 8(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    addsd 32(%rsp), %xmm3
    subsd 88(%rsp), %xmm3
    movsd 56(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd 0(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm5, %xmm3
    movapd %xmm3, %xmm10
    movapd %xmm2, %xmm11
    movapd %xmm1, %xmm12
    movapd %xmm10, %xmm13
    subsd 8(%rsp), %xmm13
    mulsd %xmm6, %xmm13
    addsd 32(%rsp), %xmm13
    ucomisd %xmm15, %xmm10
    jb .Lqs_neg
    STAR %xmm8, 208, 288, %xmm11, 32, 8
    jmp .Lvisc
.Lqs_neg:
    ucomisd %xmm15, %xmm9
    jb .Lcopy_FR
    STAR %xmm9, 248, 328, %xmm12, 88, 64
    jmp .Lvisc

.Lcopy_FL:
    leaq 288(%rsp), %rsi
    jmp .Lcopy
.Lcopy_FR:
    leaq 328(%rsp), %rsi
.Lcopy:
    xorl %r10d, %r10d
.Lcopy_loop:
    movq (%rsi,%r10), %rax
    movq %rax, (%rdx,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lcopy_loop
    jmp .Lvisc
.Lzero:
    xorl %r10d, %r10d
.Lzero_loop:
    movq $0, (%rdx,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lzero_loop

.Lvisc:
    leaq -56(%rdi), %rsi
    movsd 8(%rsi), %xmm10
    subsd 8(%rdi), %xmm10
    maxsd c_zero(%rip), %xmm10
    mulsd 192(%rsp), %xmm10
    movsd 8(%rsi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 0(%rsi), %xmm11
    mulsd c_half(%rip), %xmm11
    mulsd %xmm0, %xmm11
    addsd 48(%rsi), %xmm11
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 0(%rdi), %xmm12
    mulsd c_half(%rip), %xmm12
    mulsd %xmm0, %xmm12
    addsd 48(%rdi), %xmm12
    movsd 0(%rsi), %xmm0
    subsd 0(%rdi), %xmm0
    mulsd %xmm10, %xmm0
    addsd 0(%rdx), %xmm0
    movsd %xmm0, 0(%rdx)
    VISC 1
    VISC 2
    VISC 3
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd 32(%rdx), %xmm11
    movsd %xmm11, 32(%rdx)

.Lnoflux:
    xorl %r10d, %r10d
.Lprev:
    movq 112(%rsp,%r10), %rax
    movq %rax, (%rsp,%r10)
    addq $8, %r10
    cmpq $56, %r10
    jb .Lprev
    incq %rbx
    cmpq %r12, %rbx
    jle .Lmain

    addq $520, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .balign 8
c_one:    .double 1.0
c_zero:   .double 0.0
c_half:   .double 0.5
c_two:    .double 2.0
c_three:  .double 3.0
c_four:   .double 4.0
c_quarter:.double 0.25
c_eps:    .double 1e-36
c_tiny99: .double 1e-99
c_085:    .double 0.85
c_075:    .double 0.75
c_01:     .double 0.1
c_06:     .double 0.6
c_03:     .double 0.3
c_13:     .double 13.0
c_12:     .double 12.0
c_6:      .double 6.0
c_7:      .double 7.0
c_11:     .double 11.0
c_5:      .double 5.0

    .section .note.GNU-stack,"",@progbits
