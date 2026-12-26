/* ni_faceflux - x86-64 SysV, AT&T syntax */
.text
.globl ni_faceflux

.set OFF_TINY,     0
.set OFF_SMALLD,   8
.set OFF_SMALLP,   16
.set OFF_CVISC,    24
.set OFF_C,        32
.set OFF_N,        40
.set OFF_Q,        48
.set OFF_SHOCK,    56
.set OFF_HYBRID,   64
.set OFF_FLUX,     72
.set OFF_PREVP,    80
.set OFF_QM,       144
.set OFF_QP,       208

.set OFF_S,        272
.set OFF_CP,       312
.set OFF_CM,       336
.set OFF_B,        360
.set OFF_TAU,      384
.set OFF_TMP,      392
.set OFF_SUM,      408
.set OFF_UPUM,     440
.set OFF_F,        456
.set OFF_AVAL,     464

.set OFF_FPTR,     496
.set OFF_HLL,      504
.set OFF_ALAR,     512
.set OFF_SLSR,     528
.set OFF_UL,       544
.set OFF_UR,       584
.set OFF_FL,       624
.set OFF_FR,       664
.set OFF_RES,      704
.set OFF_LMRM,     744
.set OFF_CONTACT,  760
.set OFF_PSTAR,    768
.set OFF_NUMDEN,   776
.set OFF_US,       792
.set OFF_LPTR,     832
.set OFF_RPTR,     840
.set OFF_NU,       848
.set OFF_UA,       856
.set OFF_UB,       896
.set OFF_APTR,     936
.set OFF_BPTR,     944

.set FRAME_SIZE,   1024

.align 16
ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME_SIZE, %rsp

    movq %rdi, OFF_N(%rsp)
    movq %rsi, OFF_Q(%rsp)
    movq %rdx, OFF_SHOCK(%rsp)
    movq %rcx, OFF_HYBRID(%rsp)
    movq %r8,  OFF_FLUX(%rsp)

    movsd %xmm0, OFF_TINY(%rsp)
    movsd %xmm1, OFF_SMALLD(%rsp)
    movsd %xmm2, OFF_SMALLP(%rsp)
    movsd %xmm3, OFF_CVISC(%rsp)

    movq $-1, OFF_C(%rsp)

.Lloop_c:
    movq OFF_C(%rsp), %rax
    movq OFF_N(%rsp), %rbx
    cmp %rbx, %rax
    jg .Ldone

    movq OFF_Q(%rsp), %r13
    movq %rax, %r10
    addq $3, %r10
    imulq $7, %r10, %r10
    leaq (%r13,%r10,8), %r10

    /* ---- flattening ---- */
    movsd 56+32(%r10), %xmm0
    movsd -56+32(%r10), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, OFF_AVAL(%rsp)

    movsd 112+32(%r10), %xmm0
    movsd -112+32(%r10), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, OFF_AVAL+8(%rsp)

    movsd OFF_AVAL+8(%rsp), %xmm1
    movsd .Lc_1em99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd OFF_AVAL(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, OFF_AVAL+16(%rsp)

    movsd 40(%r10), %xmm1
    movsd 32(%r10), %xmm2
    mulsd %xmm2, %xmm1
    movsd OFF_AVAL(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, OFF_F(%rsp)

    movsd .Lc_085(%rip), %xmm0
    subsd OFF_AVAL+16(%rsp), %xmm0
    mulsd .Lc_10(%rip), %xmm0
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, OFF_AVAL+16(%rsp)

    movsd .Lc_1(%rip), %xmm3

    movsd 56+8(%r10), %xmm1
    movsd 8(%r10), %xmm2
    comisd %xmm2, %xmm1
    jae .Lskip_f

    movsd .Lc_075(%rip), %xmm0
    subsd OFF_F(%rsp), %xmm0
    mulsd .Lc_2(%rip), %xmm0
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd OFF_AVAL+16(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, %xmm3
.Lskip_f:
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm3
    movsd %xmm3, OFF_F(%rsp)

    /* ---- reconstruct loop over v=0..6 ---- */
    xorq %r11, %r11
.Lrecon_loop:
    cmpq $7, %r11
    jge .Lrecon_done

    movsd -112(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S(%rsp)
    movsd -56(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+8(%rsp)
    movsd (%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+16(%rsp)
    movsd 56(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+24(%rsp)
    movsd 112(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+32(%rsp)

    movsd OFF_S(%rsp), %xmm0
    movsd OFF_S+8(%rsp), %xmm1
    movsd OFF_S+16(%rsp), %xmm2
    movsd OFF_S+24(%rsp), %xmm3
    movsd OFF_S+32(%rsp), %xmm4

    movsd %xmm0, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CP(%rsp)

    xorpd %xmm5, %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CP+8(%rsp)

    movsd %xmm2, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CP+16(%rsp)

    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CM(%rsp)

    movsd %xmm1, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CM+8(%rsp)

    movsd %xmm2, %xmm5
    mulsd .Lc_11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CM+16(%rsp)

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, OFF_TMP(%rsp)

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .Lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc_3(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_TMP+8(%rsp)

    movsd OFF_TMP(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd OFF_TMP+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B(%rsp)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, OFF_TMP(%rsp)

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    movsd %xmm6, OFF_TMP+8(%rsp)

    movsd OFF_TMP(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd OFF_TMP+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+8(%rsp)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, OFF_TMP(%rsp)

    movsd %xmm2, %xmm6
    mulsd .Lc_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, OFF_TMP+8(%rsp)

    movsd OFF_TMP(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd OFF_TMP+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+16(%rsp)

    movsd OFF_B(%rsp), %xmm5
    subsd OFF_B+16(%rsp), %xmm5
    movapd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, OFF_TAU(%rsp)

    movsd OFF_B(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    movsd OFF_TAU(%rsp), %xmm6
    divsd %xmm7, %xmm6
    movsd .Lc_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B(%rsp)

    movsd OFF_B+8(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    movsd OFF_TAU(%rsp), %xmm6
    divsd %xmm7, %xmm6
    movsd .Lc_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+8(%rsp)

    movsd OFF_B+16(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    movsd OFF_TAU(%rsp), %xmm6
    divsd %xmm7, %xmm6
    movsd .Lc_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+16(%rsp)

    movsd OFF_B(%rsp), %xmm5
    mulsd .Lc_01(%rip), %xmm5
    movsd OFF_B+8(%rsp), %xmm6
    mulsd .Lc_06(%rip), %xmm6
    movsd OFF_B+16(%rsp), %xmm7
    mulsd .Lc_03(%rip), %xmm7
    movsd %xmm5, OFF_SUM+8(%rsp)
    movsd %xmm6, OFF_SUM+16(%rsp)
    movsd %xmm7, OFF_SUM+24(%rsp)
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, OFF_SUM(%rsp)

    movsd OFF_SUM+8(%rsp), %xmm0
    divsd OFF_SUM(%rsp), %xmm0
    mulsd OFF_CP(%rsp), %xmm0
    movsd OFF_SUM+16(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CP+8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_SUM+24(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CP+16(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_UPUM(%rsp)

    movsd OFF_B(%rsp), %xmm5
    mulsd .Lc_03(%rip), %xmm5
    movsd OFF_B+8(%rsp), %xmm6
    mulsd .Lc_06(%rip), %xmm6
    movsd OFF_B+16(%rsp), %xmm7
    mulsd .Lc_01(%rip), %xmm7
    movsd %xmm5, OFF_SUM+8(%rsp)
    movsd %xmm6, OFF_SUM+16(%rsp)
    movsd %xmm7, OFF_SUM+24(%rsp)
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, OFF_SUM(%rsp)

    movsd OFF_SUM+8(%rsp), %xmm0
    divsd OFF_SUM(%rsp), %xmm0
    mulsd OFF_CM(%rsp), %xmm0
    movsd OFF_SUM+16(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CM+8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_SUM+24(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CM+16(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_UPUM+8(%rsp)

    movsd OFF_F(%rsp), %xmm3
    movsd .Lc_1(%rip), %xmm4
    subsd %xmm3, %xmm4

    movsd OFF_UPUM+8(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    movsd OFF_S+16(%rsp), %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm0

    movsd OFF_UPUM(%rsp), %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm1

    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm5, %xmm7
    subsd %xmm0, %xmm7
    mulsd %xmm7, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    ja .Lrecon_keep
    movsd %xmm5, %xmm0
    movsd %xmm5, %xmm1
.Lrecon_keep:
    movsd %xmm0, OFF_QM(%rsp,%r11,8)
    movsd %xmm1, OFF_QP(%rsp,%r11,8)

    incq %r11
    jmp .Lrecon_loop

.Lrecon_done:
    movsd OFF_QM(%rsp), %xmm0
    movsd OFF_SMALLD(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QM(%rsp)
    movsd OFF_QM+32(%rsp), %xmm0
    movsd OFF_SMALLP(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QM+32(%rsp)

    movsd OFF_QP(%rsp), %xmm0
    movsd OFF_SMALLD(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QP(%rsp)
    movsd OFF_QP+32(%rsp), %xmm0
    movsd OFF_SMALLP(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QP+32(%rsp)

    movq OFF_C(%rsp), %rax
    cmp $0, %rax
    jl .Lstore_prevp

    movq OFF_FLUX(%rsp), %rdi
    movq %rax, %rcx
    imulq $5, %rcx, %rcx
    leaq (%rdi,%rcx,8), %rdi
    movq %rdi, OFF_FPTR(%rsp)

    /* hll = hybrid && (shock[c] || shock[c+1])  -- shock is array of 8-byte longs,
       shock[i+1] is for cell i, so for cell c: shock[c+1]; for cell c+1: shock[c+2] */
    movq $0, OFF_HLL(%rsp)
    movq OFF_HYBRID(%rsp), %rdx
    cmp $0, %rdx
    je .Lhllset_done
    movq OFF_SHOCK(%rsp), %r14
    movq %rax, %rcx
    addq $1, %rcx
    movq (%r14,%rcx,8), %r8
    movq %rax, %rcx
    addq $2, %rcx
    movq (%r14,%rcx,8), %r9
    orq %r9, %r8
    cmp $0, %r8
    je .Lhllset_done
    movq $1, OFF_HLL(%rsp)
.Lhllset_done:

    leaq OFF_PREVP(%rsp), %r10
    leaq OFF_QM(%rsp), %r11
    movq %r10, OFF_LPTR(%rsp)
    movq %r11, OFF_RPTR(%rsp)

    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r10), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1
    minsd %xmm1, %xmm0

    movsd OFF_TINY(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lriemann_full

    movq OFF_FPTR(%rsp), %rdi
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)
    jmp .Lafter_riemann

.Lriemann_full:
    movq OFF_LPTR(%rsp), %r10
    movq OFF_RPTR(%rsp), %r11

    movsd 40(%r10), %xmm0
    mulsd 32(%r10), %xmm0
    divsd (%r10), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_ALAR(%rsp)

    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd (%r11), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_ALAR+8(%rsp)

    movsd 8(%r10), %xmm0
    subsd OFF_ALAR(%rsp), %xmm0
    movsd 8(%r11), %xmm1
    subsd OFF_ALAR+8(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_SLSR(%rsp)

    movsd 8(%r10), %xmm0
    addsd OFF_ALAR(%rsp), %xmm0
    movsd 8(%r11), %xmm1
    addsd OFF_ALAR+8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_SLSR+8(%rsp)

    movsd (%r10), %xmm0
    movsd %xmm0, OFF_UL(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UL+8(%rsp)
    movsd 16(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UL+16(%rsp)
    movsd 24(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UL+24(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, OFF_UL+32(%rsp)

    movsd (%r11), %xmm0
    movsd %xmm0, OFF_UR(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UR+8(%rsp)
    movsd 16(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UR+16(%rsp)
    movsd 24(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UR+24(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r11), %xmm1
    movsd %xmm1, OFF_UR+32(%rsp)

    movsd 8(%r10), %xmm0
    movsd OFF_UL(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL(%rsp)
    movsd OFF_UL+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r10), %xmm1
    movsd %xmm1, OFF_FL+8(%rsp)
    movsd OFF_UL+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL+16(%rsp)
    movsd OFF_UL+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL+24(%rsp)
    movsd OFF_UL+32(%rsp), %xmm1
    addsd 32(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL+32(%rsp)

    movsd 8(%r11), %xmm0
    movsd OFF_UR(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR(%rsp)
    movsd OFF_UR+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r11), %xmm1
    movsd %xmm1, OFF_FR+8(%rsp)
    movsd OFF_UR+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR+16(%rsp)
    movsd OFF_UR+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR+24(%rsp)
    movsd OFF_UR+32(%rsp), %xmm1
    addsd 32(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR+32(%rsp)

    movq OFF_HLL(%rsp), %rax
    cmp $0, %rax
    jz .Lnot_hll

    movsd OFF_SLSR(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhll_left
    movsd OFF_SLSR+8(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhll_right

    xorq %rcx, %rcx
.Lhll_mix:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_SLSR+8(%rsp), %xmm0
    movsd OFF_FL(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd OFF_SLSR(%rsp), %xmm2
    movsd OFF_FR(%rsp,%rcx,8), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd OFF_UR(%rsp,%rcx,8), %xmm5
    subsd OFF_UL(%rsp,%rcx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1
    movsd %xmm0, %xmm6
    subsd %xmm2, %xmm6
    divsd %xmm6, %xmm1
    movsd %xmm1, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhll_mix

.Lhll_left:
    xorq %rcx, %rcx
.Lhll_left_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhll_left_copy

.Lhll_right:
    xorq %rcx, %rcx
.Lhll_right_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FR(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhll_right_copy

.Lnot_hll:
    movsd OFF_SLSR(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_left
    movsd OFF_SLSR+8(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhllc_right

    movq OFF_LPTR(%rsp), %r10
    movq OFF_RPTR(%rsp), %r11

    movsd (%r10), %xmm0
    movsd OFF_SLSR(%rsp), %xmm1
    subsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_LMRM(%rsp)

    movsd (%r11), %xmm0
    movsd OFF_SLSR+8(%rsp), %xmm1
    subsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_LMRM+8(%rsp)

    movsd OFF_LMRM+8(%rsp), %xmm0
    mulsd 8(%r11), %xmm0
    movsd OFF_LMRM(%rsp), %xmm1
    mulsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    addsd 32(%r10), %xmm0
    subsd 32(%r11), %xmm0
    movsd OFF_LMRM+8(%rsp), %xmm1
    subsd OFF_LMRM(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, OFF_CONTACT(%rsp)

    movsd OFF_LMRM(%rsp), %xmm1
    movsd OFF_CONTACT(%rsp), %xmm2
    subsd 8(%r10), %xmm2
    mulsd %xmm1, %xmm2
    addsd 32(%r10), %xmm2
    movsd %xmm2, OFF_PSTAR(%rsp)

    movsd OFF_CONTACT(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_contact_neg

    movsd 8(%r10), %xmm0
    movsd OFF_SLSR(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, OFF_NUMDEN(%rsp)
    movsd OFF_SLSR(%rsp), %xmm2
    subsd OFF_CONTACT(%rsp), %xmm2
    movsd %xmm2, OFF_NUMDEN+8(%rsp)

    movsd (%r10), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US(%rsp)

    movsd OFF_UL+16(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+16(%rsp)

    movsd OFF_UL+24(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+24(%rsp)

    movsd OFF_US(%rsp), %xmm3
    mulsd OFF_CONTACT(%rsp), %xmm3
    movsd %xmm3, OFF_US+8(%rsp)

    movsd OFF_UL+32(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    movsd OFF_PSTAR(%rsp), %xmm4
    mulsd OFF_CONTACT(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 32(%r10), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+32(%rsp)

    xorq %rcx, %rcx
.LstarL_F:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    movsd OFF_US(%rsp,%rcx,8), %xmm1
    subsd OFF_UL(%rsp,%rcx,8), %xmm1
    mulsd OFF_SLSR(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .LstarL_F

.Lhllc_contact_neg:
    movsd 8(%r11), %xmm0
    movsd OFF_SLSR+8(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, OFF_NUMDEN(%rsp)
    movsd OFF_SLSR+8(%rsp), %xmm2
    subsd OFF_CONTACT(%rsp), %xmm2
    movsd %xmm2, OFF_NUMDEN+8(%rsp)

    movsd (%r11), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US(%rsp)

    movsd OFF_UR+16(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+16(%rsp)

    movsd OFF_UR+24(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+24(%rsp)

    movsd OFF_US(%rsp), %xmm3
    mulsd OFF_CONTACT(%rsp), %xmm3
    movsd %xmm3, OFF_US+8(%rsp)

    movsd OFF_UR+32(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    movsd OFF_PSTAR(%rsp), %xmm4
    mulsd OFF_CONTACT(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 32(%r11), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+32(%rsp)

    xorq %rcx, %rcx
.LstarR_F:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FR(%rsp,%rcx,8), %xmm0
    movsd OFF_US(%rsp,%rcx,8), %xmm1
    subsd OFF_UR(%rsp,%rcx,8), %xmm1
    mulsd OFF_SLSR+8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .LstarR_F

.Lhllc_left:
    xorq %rcx, %rcx
.Lhllc_left_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhllc_left_copy

.Lhllc_right:
    xorq %rcx, %rcx
.Lhllc_right_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FR(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhllc_right_copy

.Lcopy_res:
    movq OFF_FPTR(%rsp), %rdi
    xorq %rcx, %rcx
.Lcopyf:
    cmp $5, %rcx
    jge .Lafter_riemann
    movsd OFF_RES(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .Lcopyf

.Lafter_riemann:
    movsd OFF_CVISC(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lstore_prevp

    movq OFF_C(%rsp), %rax
    movq OFF_Q(%rsp), %r13
    movq %rax, %r10
    addq $2, %r10
    imulq $7, %r10, %r10
    leaq (%r13,%r10,8), %r10
    movq %rax, %r11
    addq $3, %r11
    imulq $7, %r11, %r11
    leaq (%r13,%r11,8), %r11
    movq %r10, OFF_APTR(%rsp)
    movq %r11, OFF_BPTR(%rsp)

    movsd 8(%r10), %xmm1
    subsd 8(%r11), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_NU(%rsp)

    movq OFF_APTR(%rsp), %r10
    movsd (%r10), %xmm0
    movsd %xmm0, OFF_UA(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UA+8(%rsp)
    movsd 16(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UA+16(%rsp)
    movsd 24(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UA+24(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, OFF_UA+32(%rsp)

    movq OFF_BPTR(%rsp), %r11
    movsd (%r11), %xmm0
    movsd %xmm0, OFF_UB(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UB+8(%rsp)
    movsd 16(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UB+16(%rsp)
    movsd 24(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UB+24(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r11), %xmm1
    movsd %xmm1, OFF_UB+32(%rsp)

    movq OFF_FPTR(%rsp), %rdi
    xorq %rcx, %rcx
.Lviscloop:
    cmp $5, %rcx
    jge .Lstore_prevp
    movsd (%rdi,%rcx,8), %xmm0
    movsd OFF_UA(%rsp,%rcx,8), %xmm1
    subsd OFF_UB(%rsp,%rcx,8), %xmm1
    mulsd OFF_NU(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .Lviscloop

.Lstore_prevp:
    xorq %rdx, %rdx
.Lcopy_prevp:
    cmp $7, %rdx
    jge .Lnext_c
    movsd OFF_QP(%rsp,%rdx,8), %xmm0
    movsd %xmm0, OFF_PREVP(%rsp,%rdx,8)
    incq %rdx
    jmp .Lcopy_prevp

.Lnext_c:
    movq OFF_C(%rsp), %rax
    incq %rax
    movq %rax, OFF_C(%rsp)
    jmp .Lloop_c

.Ldone:
    add $FRAME_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lc_1em99:   .double 1e-99
.Lc_1em36:   .double 1e-36
.Lc_085:     .double 0.85
.Lc_075:     .double 0.75
.Lc_10:      .double 10.0
.Lc_2:       .double 2.0
.Lc_1:       .double 1.0
.Lc_7:       .double 7.0
.Lc_11:      .double 11.0
.Lc_5:       .double 5.0
.Lc_4:       .double 4.0
.Lc_3:       .double 3.0
.Lc_1o6:     .double 0.16666666666666666
.Lc_13o12:   .double 1.0833333333333333
.Lc_025:     .double 0.25
.Lc_01:      .double 0.1
.Lc_06:      .double 0.6
.Lc_03:      .double 0.3
.Lc_05:      .double 0.5
