    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

# Stack frame layout (offsets from %rsp):
#   0 prevp[7]   56 qm[7]   112 qp[7]   168 ul[5]   208 ur[5]
#   248 fl[5]    288 fr[5]  328 us[5]
#   368 tiny  376 smalldens  384 smallpres  392 cvisc  400 f
#   408..448 cp1,cp2,cp3,cm1,cm2,cm3   456 sl   464 sr

.macro CONS sreg, soff, dreg, doff
    movsd \soff(\sreg), %xmm0
    movsd %xmm0, \doff(\dreg)
    movsd \soff+8(\sreg), %xmm1
    movsd \soff+16(\sreg), %xmm2
    movsd \soff+24(\sreg), %xmm3
    movapd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, \doff+8(\dreg)
    movapd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm4, \doff+16(\dreg)
    movapd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, \doff+24(\dreg)
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    mulsd .C05(%rip), %xmm0
    mulsd %xmm1, %xmm0
    addsd \soff+48(\sreg), %xmm0
    movsd %xmm0, \doff+32(\dreg)
.endm

.macro PHYS qoff, uoff, foff
    movsd \qoff+8(%rsp), %xmm0
    movsd \qoff+32(%rsp), %xmm1
    movsd \uoff(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \foff(%rsp)
    movsd \uoff+8(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, \foff+8(%rsp)
    movsd \uoff+16(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \foff+16(%rsp)
    movsd \uoff+24(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \foff+24(%rsp)
    movsd \uoff+32(%rsp), %xmm2
    addsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \foff+32(%rsp)
.endm

# dst = w1/sum*k1 + w2/sum*k2 + w3/sum*k3 ; weights in xmm5..7
.macro WSUM a1, a2, a3, k1, k2, k3, dst
    movapd %xmm5, %xmm8
    mulsd \a1(%rip), %xmm8
    movapd %xmm6, %xmm9
    mulsd \a2(%rip), %xmm9
    movapd %xmm7, %xmm10
    mulsd \a3(%rip), %xmm10
    movapd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm8, \dst
    divsd %xmm11, \dst
    mulsd \k1(%rsp), \dst
    movapd %xmm9, %xmm13
    divsd %xmm11, %xmm13
    mulsd \k2(%rsp), %xmm13
    addsd %xmm13, \dst
    movapd %xmm10, %xmm13
    divsd %xmm11, %xmm13
    mulsd \k3(%rsp), %xmm13
    addsd %xmm13, \dst
.endm

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $520, %rsp
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbp
    movsd %xmm0, 368(%rsp)
    movsd %xmm1, 376(%rsp)
    movsd %xmm2, 384(%rsp)
    movsd %xmm3, 392(%rsp)
    mov $-1, %rbx

.Lloop:
    lea 3(%rbx), %rcx
    imul $56, %rcx, %rcx
    lea (%r13,%rcx), %r10

    # flattening
    movsd 88(%r10), %xmm0
    subsd -24(%r10), %xmm0
    movsd 144(%r10), %xmm1
    subsd -80(%r10), %xmm1
    movapd .Labs(%rip), %xmm2
    andpd %xmm2, %xmm0
    andpd %xmm2, %xmm1
    maxsd .C1e99(%rip), %xmm1
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movsd 40(%r10), %xmm4
    mulsd 32(%r10), %xmm4
    movapd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    movsd .C085(%rip), %xmm6
    subsd %xmm3, %xmm6
    divsd .C010(%rip), %xmm6
    minsd .C1(%rip), %xmm6
    maxsd .C0(%rip), %xmm6
    movsd .C1(%rip), %xmm7
    movsd 64(%r10), %xmm0
    ucomisd 8(%r10), %xmm0
    jae .Lflatend
    movsd .C075(%rip), %xmm1
    subsd %xmm5, %xmm1
    divsd .C050(%rip), %xmm1
    minsd .C1(%rip), %xmm1
    movapd %xmm6, %xmm7
    maxsd %xmm1, %xmm7
.Lflatend:
    minsd .C1(%rip), %xmm7
    movsd %xmm7, 400(%rsp)

    # reconstruct
    xor %r11d, %r11d
.Lrec:
    movsd -112(%r10,%r11), %xmm0
    movsd -56(%r10,%r11), %xmm1
    movsd 0(%r10,%r11), %xmm2
    movsd 56(%r10,%r11), %xmm3
    movsd 112(%r10,%r11), %xmm4
    # cp1
    movapd %xmm0, %xmm5
    mulsd .C2(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .C7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .C11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .C6(%rip), %xmm5
    movsd %xmm5, 408(%rsp)
    # cp2
    movapd %xmm2, %xmm5
    mulsd .C5(%rip), %xmm5
    subsd %xmm1, %xmm5
    movapd %xmm3, %xmm6
    mulsd .C2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .C6(%rip), %xmm5
    movsd %xmm5, 416(%rsp)
    # cp3
    movapd %xmm2, %xmm5
    mulsd .C2(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd .C5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd .C6(%rip), %xmm5
    movsd %xmm5, 424(%rsp)
    # cm1
    movapd %xmm1, %xmm5
    mulsd .C5(%rip), %xmm5
    subsd %xmm0, %xmm5
    movapd %xmm2, %xmm6
    mulsd .C2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .C6(%rip), %xmm5
    movsd %xmm5, 432(%rsp)
    # cm2
    movapd %xmm1, %xmm5
    mulsd .C2(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd .C5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    divsd .C6(%rip), %xmm5
    movsd %xmm5, 440(%rsp)
    # cm3
    movapd %xmm2, %xmm5
    mulsd .C11(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd .C7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd .C2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .C6(%rip), %xmm5
    movsd %xmm5, 448(%rsp)

    # b1
    movapd %xmm1, %xmm8
    mulsd .C2(%rip), %xmm8
    movapd %xmm0, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm2, %xmm9
    movapd %xmm1, %xmm8
    mulsd .C4(%rip), %xmm8
    movapd %xmm0, %xmm10
    subsd %xmm8, %xmm10
    movapd %xmm2, %xmm8
    mulsd .C3(%rip), %xmm8
    addsd %xmm8, %xmm10
    mulsd %xmm9, %xmm9
    mulsd .C1312(%rip), %xmm9
    mulsd %xmm10, %xmm10
    mulsd .C025(%rip), %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm9, %xmm5
    # b2
    movapd %xmm2, %xmm8
    mulsd .C2(%rip), %xmm8
    movapd %xmm1, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm3, %xmm9
    movapd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm9, %xmm9
    mulsd .C1312(%rip), %xmm9
    mulsd %xmm10, %xmm10
    mulsd .C025(%rip), %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm9, %xmm6
    # b3
    movapd %xmm3, %xmm8
    mulsd .C2(%rip), %xmm8
    movapd %xmm2, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm4, %xmm9
    movapd %xmm2, %xmm10
    mulsd .C3(%rip), %xmm10
    movapd %xmm3, %xmm8
    mulsd .C4(%rip), %xmm8
    subsd %xmm8, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm9, %xmm9
    mulsd .C1312(%rip), %xmm9
    mulsd %xmm10, %xmm10
    mulsd .C025(%rip), %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm9, %xmm7
    # tau
    movapd %xmm5, %xmm11
    subsd %xmm7, %xmm11
    movapd .Labs(%rip), %xmm8
    andpd %xmm8, %xmm11
    movapd %xmm5, %xmm8
    addsd .C1e36(%rip), %xmm8
    movapd %xmm11, %xmm9
    divsd %xmm8, %xmm9
    addsd .C1(%rip), %xmm9
    movapd %xmm9, %xmm5
    movapd %xmm6, %xmm8
    addsd .C1e36(%rip), %xmm8
    movapd %xmm11, %xmm9
    divsd %xmm8, %xmm9
    addsd .C1(%rip), %xmm9
    movapd %xmm9, %xmm6
    movapd %xmm7, %xmm8
    addsd .C1e36(%rip), %xmm8
    movapd %xmm11, %xmm9
    divsd %xmm8, %xmm9
    addsd .C1(%rip), %xmm9
    movapd %xmm9, %xmm7

    WSUM .C01, .C06, .C03, 408, 416, 424, %xmm12
    WSUM .C03, .C06, .C01, 432, 440, 448, %xmm14

    movsd .C1(%rip), %xmm13
    subsd 400(%rsp), %xmm13
    mulsd %xmm2, %xmm13
    mulsd 400(%rsp), %xmm14
    addsd %xmm13, %xmm14
    mulsd 400(%rsp), %xmm12
    addsd %xmm13, %xmm12

    movapd %xmm12, %xmm8
    subsd %xmm2, %xmm8
    movapd %xmm2, %xmm9
    subsd %xmm14, %xmm9
    mulsd %xmm9, %xmm8
    pxor %xmm10, %xmm10
    ucomisd %xmm8, %xmm10
    jb .Lkeep
    movapd %xmm2, %xmm14
    movapd %xmm2, %xmm12
.Lkeep:
    movsd %xmm14, 56(%rsp,%r11)
    movsd %xmm12, 112(%rsp,%r11)
    add $8, %r11
    cmp $56, %r11
    jb .Lrec

    # clamps
    movsd 376(%rsp), %xmm2
    movsd 384(%rsp), %xmm3
    movsd 56(%rsp), %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 88(%rsp), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 112(%rsp), %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, 112(%rsp)
    movsd 144(%rsp), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm0, 144(%rsp)

    test %rbx, %rbx
    js .Lcopy

    # riemann
    lea (%rbx,%rbx,4), %rax
    lea (%rbp,%rax,8), %rdi
    movsd 0(%rsp), %xmm0
    minsd 56(%rsp), %xmm0
    minsd 32(%rsp), %xmm0
    minsd 88(%rsp), %xmm0
    movsd 368(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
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
    subsd %xmm0, %xmm2
    movsd 64(%rsp), %xmm3
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2
    movsd %xmm2, 456(%rsp)
    movsd 8(%rsp), %xmm4
    addsd %xmm0, %xmm4
    movsd 64(%rsp), %xmm5
    addsd %xmm1, %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 464(%rsp)

    CONS %rsp, 0, %rsp, 168
    CONS %rsp, 56, %rsp, 208
    PHYS 0, 168, 248
    PHYS 56, 208, 288

    xor %esi, %esi
    test %r15, %r15
    jz .Lnh
    mov (%r14,%rbx,8), %rax
    or 8(%r14,%rbx,8), %rax
    setne %sil
.Lnh:
    movsd 456(%rsp), %xmm4
    movsd 464(%rsp), %xmm5
    pxor %xmm6, %xmm6
    test %esi, %esi
    jz .Lhllc
    ucomisd %xmm6, %xmm4
    ja .LcopyFl
    ucomisd %xmm5, %xmm6
    ja .LcopyFr
    movapd %xmm5, %xmm7
    subsd %xmm4, %xmm7
    movapd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    xor %r11d, %r11d
.Lhl:
    movapd %xmm5, %xmm0
    mulsd 248(%rsp,%r11), %xmm0
    movapd %xmm4, %xmm1
    mulsd 288(%rsp,%r11), %xmm1
    subsd %xmm1, %xmm0
    movsd 208(%rsp,%r11), %xmm2
    subsd 168(%rsp,%r11), %xmm2
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm7, %xmm0
    movsd %xmm0, (%rdi,%r11)
    add $8, %r11
    cmp $40, %r11
    jb .Lhl
    jmp .Lvisc

.Lhllc:
    ucomisd %xmm6, %xmm4
    jae .LcopyFl
    ucomisd %xmm5, %xmm6
    ja .LcopyFr
    movapd %xmm4, %xmm0
    subsd 8(%rsp), %xmm0
    mulsd 0(%rsp), %xmm0
    movapd %xmm5, %xmm1
    subsd 64(%rsp), %xmm1
    mulsd 56(%rsp), %xmm1
    movapd %xmm1, %xmm2
    mulsd 64(%rsp), %xmm2
    movapd %xmm0, %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    addsd 32(%rsp), %xmm2
    subsd 88(%rsp), %xmm2
    movapd %xmm1, %xmm3
    subsd %xmm0, %xmm3
    divsd %xmm3, %xmm2
    movapd %xmm2, %xmm3
    subsd 8(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    addsd 32(%rsp), %xmm3
    movapd %xmm2, %xmm0
    movapd %xmm3, %xmm1
    ucomisd %xmm6, %xmm0
    jae .Lleft
    movapd %xmm5, %xmm4
    lea 56(%rsp), %rax
    lea 208(%rsp), %rdx
    lea 288(%rsp), %rcx
    jmp .Lstar
.Lleft:
    lea 0(%rsp), %rax
    lea 168(%rsp), %rdx
    lea 248(%rsp), %rcx
.Lstar:
    movapd %xmm4, %xmm2
    subsd 8(%rax), %xmm2
    movapd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    movsd (%rax), %xmm5
    mulsd %xmm2, %xmm5
    divsd %xmm3, %xmm5
    movsd %xmm5, 328(%rsp)
    movsd 16(%rdx), %xmm6
    mulsd %xmm2, %xmm6
    divsd %xmm3, %xmm6
    movsd %xmm6, 344(%rsp)
    movsd 24(%rdx), %xmm6
    mulsd %xmm2, %xmm6
    divsd %xmm3, %xmm6
    movsd %xmm6, 352(%rsp)
    mulsd %xmm0, %xmm5
    movsd %xmm5, 336(%rsp)
    movsd 32(%rdx), %xmm8
    mulsd %xmm2, %xmm8
    movapd %xmm1, %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm9, %xmm8
    movsd 32(%rax), %xmm9
    mulsd 8(%rax), %xmm9
    subsd %xmm9, %xmm8
    divsd %xmm3, %xmm8
    movsd %xmm8, 360(%rsp)
    xor %r11d, %r11d
.Lsf:
    movsd 328(%rsp,%r11), %xmm5
    subsd (%rdx,%r11), %xmm5
    mulsd %xmm4, %xmm5
    addsd (%rcx,%r11), %xmm5
    movsd %xmm5, (%rdi,%r11)
    add $8, %r11
    cmp $40, %r11
    jb .Lsf
    jmp .Lvisc

.LcopyFl:
    xor %r11d, %r11d
.Lcl:
    movsd 248(%rsp,%r11), %xmm0
    movsd %xmm0, (%rdi,%r11)
    add $8, %r11
    cmp $40, %r11
    jb .Lcl
    jmp .Lvisc

.LcopyFr:
    xor %r11d, %r11d
.Lcr:
    movsd 288(%rsp,%r11), %xmm0
    movsd %xmm0, (%rdi,%r11)
    add $8, %r11
    cmp $40, %r11
    jb .Lcr
    jmp .Lvisc

.Lzero:
    movq $0, 0(%rdi)
    movq $0, 8(%rdi)
    movq $0, 16(%rdi)
    movq $0, 24(%rdi)
    movq $0, 32(%rdi)

.Lvisc:
    movsd 392(%rsp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp .Ldovisc
    je .Lcopy
.Ldovisc:
    CONS %r10, -56, %rsp, 168
    CONS %r10, 0, %rsp, 208
    movsd -48(%r10), %xmm1
    subsd 8(%r10), %xmm1
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd 392(%rsp), %xmm1
    xor %r11d, %r11d
.Lvl:
    movsd 168(%rsp,%r11), %xmm0
    subsd 208(%rsp,%r11), %xmm0
    mulsd %xmm1, %xmm0
    addsd (%rdi,%r11), %xmm0
    movsd %xmm0, (%rdi,%r11)
    add $8, %r11
    cmp $40, %r11
    jb .Lvl

.Lcopy:
    xor %r11d, %r11d
.Lcp:
    movsd 112(%rsp,%r11), %xmm0
    movsd %xmm0, 0(%rsp,%r11)
    add $8, %r11
    cmp $56, %r11
    jb .Lcp
    inc %rbx
    cmp %r12, %rbx
    jle .Lloop

    add $520, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .balign 16
.Labs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
.C0:    .double 0.0
.C1:    .double 1.0
.C2:    .double 2.0
.C3:    .double 3.0
.C4:    .double 4.0
.C5:    .double 5.0
.C6:    .double 6.0
.C7:    .double 7.0
.C11:   .double 11.0
.C05:   .double 0.5
.C050:  .double 0.50
.C075:  .double 0.75
.C085:  .double 0.85
.C010:  .double 0.10
.C01:   .double 0.1
.C03:   .double 0.3
.C06:   .double 0.6
.C025:  .double 0.25
.C1312: .double 1.08333333333333333333333
.C1e36: .double 1e-36
.C1e99: .double 1e-99

    .section .note.GNU-stack,"",@progbits
