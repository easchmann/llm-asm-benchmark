/* spark_faceflux: x86-64 SysV, AT&T syntax, SSE2 only */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
c_1_0:     .double 1.0
c_0_0:     .double 0.0
c_1e_99:   .double 1e-99
c_0_85:    .double 0.85
c_10_0:    .double 10.0
c_0_75:    .double 0.75
c_2_0:     .double 2.0
c_3_0:     .double 3.0
c_4_0:     .double 4.0
c_13_12:   .double 1.08333333333333333
c_0_25:    .double 0.25
c_1e_36:   .double 1e-36
c_0_1:     .double 0.1
c_0_6:     .double 0.6
c_0_3:     .double 0.3
c_1_3:     .double 0.333333333333333333
c_7_6:     .double 1.16666666666666667
c_11_6:    .double 1.83333333333333333
c_1_6:     .double 0.166666666666666667
c_5_6:     .double 0.833333333333333333
c_0_5:     .double 0.5

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov  %rsp, %rbp
    sub  $448, %rsp

    mov  %rdi, %rbx          # n
    mov  %rsi, %r13          # q
    mov  %rdx, %r14          # shock
    movq %rcx, -40(%rbp)     # hybrid
    mov  %r8,  %r15          # flux
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc

    mov $-1, %r12
.Lmainloop:
    cmp %rbx, %r12
    jg  .Lmainloop_end

    mov %r12, %r9
    call .Lflattening
    mov %r12, %r9
    call .Lreconstruct

    test %r12, %r12
    jl  .Lskip_riemann

    movq -40(%rbp), %r8
    movq (%r14,%r12,8), %rax
    movq 8(%r14,%r12,8), %rdx
    or   %rdx, %rax
    and  %rax, %r8            # hll flag

    lea -232(%rbp), %rdi       # L = prevp
    lea -104(%rbp), %rsi       # R = qm
    mov %r8, %rdx
    mov %r12, %rax
    imul $40, %rax
    add %r15, %rax
    mov %rax, %rcx
    call .Lriemann

    mov %r12, %rax
    imul $56, %rax
    add %r13, %rax
    add $224, %rax             # rax = &Q(c,0) = b
    lea -56(%rax), %rcx        # rcx = &Q(c-1,0) = a

    movsd 8(%rcx), %xmm0
    subsd 8(%rax), %xmm0       # d = a.velx - b.velx
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0         # avisc

    movsd 8(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd c_0_5(%rip), %xmm2
    mulsd 0(%rcx), %xmm2
    addsd 48(%rcx), %xmm2       # ea

    movsd 8(%rax), %xmm3
    mulsd %xmm3, %xmm3
    movsd 16(%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd c_0_5(%rip), %xmm3
    mulsd 0(%rax), %xmm3
    addsd 48(%rax), %xmm3       # eb

    mov %r12, %r8
    imul $40, %r8
    add %r15, %r8

    movsd 0(%rcx), %xmm4
    subsd 0(%rax), %xmm4
    mulsd %xmm0, %xmm4
    addsd 0(%r8), %xmm4
    movsd %xmm4, 0(%r8)

    movsd 0(%rcx), %xmm4
    mulsd 8(%rcx), %xmm4
    movsd 0(%rax), %xmm5
    mulsd 8(%rax), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    addsd 8(%r8), %xmm4
    movsd %xmm4, 8(%r8)

    movsd 0(%rcx), %xmm4
    mulsd 16(%rcx), %xmm4
    movsd 0(%rax), %xmm5
    mulsd 16(%rax), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    addsd 16(%r8), %xmm4
    movsd %xmm4, 16(%r8)

    movsd 0(%rcx), %xmm4
    mulsd 24(%rcx), %xmm4
    movsd 0(%rax), %xmm5
    mulsd 24(%rax), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    addsd 24(%r8), %xmm4
    movsd %xmm4, 24(%r8)

    movapd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    addsd 32(%r8), %xmm4
    movsd %xmm4, 32(%r8)

.Lskip_riemann:
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)

    inc %r12
    jmp .Lmainloop

.Lmainloop_end:
    add $448, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# ---------------------------------------------------------------
# flattening: in r9=i, r13=q.  out xmm0=f
# ---------------------------------------------------------------
.Lflattening:
    movsd c_1_0(%rip), %xmm0
    imul $56, %r9, %r10
    add %r13, %r10
    add $224, %r10

    # d = -1
    movsd 32(%r10), %xmm1
    subsd -80(%r10), %xmm1
    movsd 88(%r10), %xmm2
    subsd -136(%r10), %xmm2
    movapd %xmm1, %xmm4
    andpd abs_mask(%rip), %xmm4
    movapd %xmm2, %xmm5
    andpd abs_mask(%rip), %xmm5
    maxsd c_1e_99(%rip), %xmm5
    movapd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    movsd -16(%r10), %xmm7
    mulsd -24(%r10), %xmm7
    movapd %xmm4, %xmm8
    divsd %xmm7, %xmm8
    movsd c_0_85(%rip), %xmm9
    subsd %xmm6, %xmm9
    mulsd c_10_0(%rip), %xmm9
    minsd c_1_0(%rip), %xmm9
    maxsd c_0_0(%rip), %xmm9
    movsd 8(%r10), %xmm10
    movsd -104(%r10), %xmm11
    comisd %xmm11, %xmm10
    jb .Lflat_m1_true
    movsd c_1_0(%rip), %xmm9
    jmp .Lflat_m1_merge
.Lflat_m1_true:
    movsd c_0_75(%rip), %xmm12
    subsd %xmm8, %xmm12
    mulsd c_2_0(%rip), %xmm12
    minsd c_1_0(%rip), %xmm12
    maxsd %xmm12, %xmm9
.Lflat_m1_merge:
    minsd %xmm9, %xmm0

    # d = 0
    movsd 88(%r10), %xmm1
    subsd -24(%r10), %xmm1
    movsd 144(%r10), %xmm2
    subsd -80(%r10), %xmm2
    movapd %xmm1, %xmm4
    andpd abs_mask(%rip), %xmm4
    movapd %xmm2, %xmm5
    andpd abs_mask(%rip), %xmm5
    maxsd c_1e_99(%rip), %xmm5
    movapd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    movsd 40(%r10), %xmm7
    mulsd 32(%r10), %xmm7
    movapd %xmm4, %xmm8
    divsd %xmm7, %xmm8
    movsd c_0_85(%rip), %xmm9
    subsd %xmm6, %xmm9
    mulsd c_10_0(%rip), %xmm9
    minsd c_1_0(%rip), %xmm9
    maxsd c_0_0(%rip), %xmm9
    movsd 64(%r10), %xmm10
    movsd -48(%r10), %xmm11
    comisd %xmm11, %xmm10
    jb .Lflat_0_true
    movsd c_1_0(%rip), %xmm9
    jmp .Lflat_0_merge
.Lflat_0_true:
    movsd c_0_75(%rip), %xmm12
    subsd %xmm8, %xmm12
    mulsd c_2_0(%rip), %xmm12
    minsd c_1_0(%rip), %xmm12
    maxsd %xmm12, %xmm9
.Lflat_0_merge:
    minsd %xmm9, %xmm0

    # d = 1
    movsd 144(%r10), %xmm1
    subsd 32(%r10), %xmm1
    movsd 200(%r10), %xmm2
    subsd -24(%r10), %xmm2
    movapd %xmm1, %xmm4
    andpd abs_mask(%rip), %xmm4
    movapd %xmm2, %xmm5
    andpd abs_mask(%rip), %xmm5
    maxsd c_1e_99(%rip), %xmm5
    movapd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    movsd 96(%r10), %xmm7
    mulsd 88(%r10), %xmm7
    movapd %xmm4, %xmm8
    divsd %xmm7, %xmm8
    movsd c_0_85(%rip), %xmm9
    subsd %xmm6, %xmm9
    mulsd c_10_0(%rip), %xmm9
    minsd c_1_0(%rip), %xmm9
    maxsd c_0_0(%rip), %xmm9
    movsd 120(%r10), %xmm10
    movsd 8(%r10), %xmm11
    comisd %xmm11, %xmm10
    jb .Lflat_p1_true
    movsd c_1_0(%rip), %xmm9
    jmp .Lflat_p1_merge
.Lflat_p1_true:
    movsd c_0_75(%rip), %xmm12
    subsd %xmm8, %xmm12
    mulsd c_2_0(%rip), %xmm12
    minsd c_1_0(%rip), %xmm12
    maxsd %xmm12, %xmm9
.Lflat_p1_merge:
    minsd %xmm9, %xmm0
    ret

# ---------------------------------------------------------------
# reconstruct: in r9=i, xmm0=f, r13=q, rbp frame.  writes QM/QP slots
# ---------------------------------------------------------------
.Lreconstruct:
    movapd %xmm0, %xmm15
    movsd c_1_0(%rip), %xmm14
    subsd %xmm0, %xmm14

    imul $56, %r9, %r10
    add %r13, %r10
    add $224, %r10

    xor %r11, %r11
.Lrecon_vloop:
    movsd -112(%r10,%r11,1), %xmm1
    movsd -56(%r10,%r11,1), %xmm2
    movsd 0(%r10,%r11,1), %xmm3
    movsd 56(%r10,%r11,1), %xmm4
    movsd 112(%r10,%r11,1), %xmm5

    movapd %xmm1, %xmm6
    movapd %xmm2, %xmm0
    mulsd c_2_0(%rip), %xmm0
    subsd %xmm0, %xmm6
    addsd %xmm3, %xmm6
    movapd %xmm1, %xmm7
    movapd %xmm2, %xmm0
    mulsd c_4_0(%rip), %xmm0
    subsd %xmm0, %xmm7
    movapd %xmm3, %xmm0
    mulsd c_3_0(%rip), %xmm0
    addsd %xmm0, %xmm7
    movapd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd c_13_12(%rip), %xmm8
    movapd %xmm7, %xmm0
    mulsd %xmm7, %xmm0
    mulsd c_0_25(%rip), %xmm0
    addsd %xmm0, %xmm8

    movapd %xmm2, %xmm6
    movapd %xmm3, %xmm0
    mulsd c_2_0(%rip), %xmm0
    subsd %xmm0, %xmm6
    addsd %xmm4, %xmm6
    movapd %xmm2, %xmm7
    subsd %xmm4, %xmm7
    movapd %xmm6, %xmm9
    mulsd %xmm6, %xmm9
    mulsd c_13_12(%rip), %xmm9
    movapd %xmm7, %xmm0
    mulsd %xmm7, %xmm0
    mulsd c_0_25(%rip), %xmm0
    addsd %xmm0, %xmm9

    movapd %xmm3, %xmm6
    movapd %xmm4, %xmm0
    mulsd c_2_0(%rip), %xmm0
    subsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    movapd %xmm3, %xmm7
    mulsd c_3_0(%rip), %xmm7
    movapd %xmm4, %xmm0
    mulsd c_4_0(%rip), %xmm0
    subsd %xmm0, %xmm7
    addsd %xmm5, %xmm7
    movapd %xmm6, %xmm10
    mulsd %xmm6, %xmm10
    mulsd c_13_12(%rip), %xmm10
    movapd %xmm7, %xmm0
    mulsd %xmm7, %xmm0
    mulsd c_0_25(%rip), %xmm0
    addsd %xmm0, %xmm10

    movapd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd abs_mask(%rip), %xmm11

    movapd %xmm8, %xmm0
    addsd c_1e_36(%rip), %xmm0
    movapd %xmm11, %xmm8
    divsd %xmm0, %xmm8
    addsd c_1_0(%rip), %xmm8

    movapd %xmm9, %xmm0
    addsd c_1e_36(%rip), %xmm0
    movapd %xmm11, %xmm9
    divsd %xmm0, %xmm9
    addsd c_1_0(%rip), %xmm9

    movapd %xmm10, %xmm0
    addsd c_1e_36(%rip), %xmm0
    movapd %xmm11, %xmm10
    divsd %xmm0, %xmm10
    addsd c_1_0(%rip), %xmm10

    movapd %xmm8, %xmm0
    mulsd c_0_1(%rip), %xmm0
    movapd %xmm9, %xmm6
    mulsd c_0_6(%rip), %xmm6
    movapd %xmm10, %xmm7
    mulsd c_0_3(%rip), %xmm7
    movapd %xmm0, %xmm12
    addsd %xmm6, %xmm12
    addsd %xmm7, %xmm12
    movsd c_1_0(%rip), %xmm13
    divsd %xmm12, %xmm13
    mulsd %xmm13, %xmm0
    mulsd %xmm13, %xmm6
    mulsd %xmm13, %xmm7

    movapd %xmm1, %xmm11
    mulsd c_1_3(%rip), %xmm11
    movapd %xmm2, %xmm12
    mulsd c_7_6(%rip), %xmm12
    subsd %xmm12, %xmm11
    movapd %xmm3, %xmm12
    mulsd c_11_6(%rip), %xmm12
    addsd %xmm12, %xmm11
    mulsd %xmm0, %xmm11
    movapd %xmm11, %xmm12

    movapd %xmm3, %xmm11
    mulsd c_5_6(%rip), %xmm11
    movapd %xmm2, %xmm13
    mulsd c_1_6(%rip), %xmm13
    subsd %xmm13, %xmm11
    movapd %xmm4, %xmm13
    mulsd c_1_3(%rip), %xmm13
    addsd %xmm13, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm12

    movapd %xmm3, %xmm11
    mulsd c_1_3(%rip), %xmm11
    movapd %xmm4, %xmm13
    mulsd c_5_6(%rip), %xmm13
    addsd %xmm13, %xmm11
    movapd %xmm5, %xmm13
    mulsd c_1_6(%rip), %xmm13
    subsd %xmm13, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm12

    mulsd %xmm15, %xmm12
    movapd %xmm3, %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm12

    movapd %xmm8, %xmm0
    mulsd c_0_3(%rip), %xmm0
    movapd %xmm9, %xmm6
    mulsd c_0_6(%rip), %xmm6
    movapd %xmm10, %xmm7
    mulsd c_0_1(%rip), %xmm7
    movapd %xmm0, %xmm13
    addsd %xmm6, %xmm13
    addsd %xmm7, %xmm13
    movsd c_1_0(%rip), %xmm9
    divsd %xmm13, %xmm9
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm6
    mulsd %xmm9, %xmm7

    movapd %xmm2, %xmm11
    mulsd c_5_6(%rip), %xmm11
    movapd %xmm1, %xmm13
    mulsd c_1_6(%rip), %xmm13
    subsd %xmm13, %xmm11
    movapd %xmm3, %xmm13
    mulsd c_1_3(%rip), %xmm13
    addsd %xmm13, %xmm11
    mulsd %xmm0, %xmm11
    movapd %xmm11, %xmm8

    movapd %xmm2, %xmm11
    mulsd c_1_3(%rip), %xmm11
    movapd %xmm3, %xmm13
    mulsd c_5_6(%rip), %xmm13
    addsd %xmm13, %xmm11
    movapd %xmm4, %xmm13
    mulsd c_1_6(%rip), %xmm13
    subsd %xmm13, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm8

    movapd %xmm3, %xmm11
    mulsd c_11_6(%rip), %xmm11
    movapd %xmm4, %xmm13
    mulsd c_7_6(%rip), %xmm13
    subsd %xmm13, %xmm11
    movapd %xmm5, %xmm13
    mulsd c_1_3(%rip), %xmm13
    addsd %xmm13, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm8

    mulsd %xmm15, %xmm8
    movapd %xmm3, %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm8

    movapd %xmm12, %xmm11
    subsd %xmm3, %xmm11
    movapd %xmm3, %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm13, %xmm11
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm11
    ja .Lrecon_skipclamp
    movapd %xmm3, %xmm12
    movapd %xmm3, %xmm8
.Lrecon_skipclamp:
    movsd %xmm12, -168(%rbp,%r11,1)
    movsd %xmm8, -104(%rbp,%r11,1)

    add $8, %r11
    cmp $56, %r11
    jl .Lrecon_vloop

    movsd -168(%rbp), %xmm0
    maxsd -16(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -136(%rbp), %xmm0
    maxsd -24(%rbp), %xmm0
    movsd %xmm0, -136(%rbp)
    movsd -104(%rbp), %xmm0
    maxsd -16(%rbp), %xmm0
    movsd %xmm0, -104(%rbp)
    movsd -72(%rbp), %xmm0
    maxsd -24(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)
    ret

# ---------------------------------------------------------------
# riemann: rdi=L, rsi=R, rdx=hll, rcx=F(out).  uses tiny from -8(%rbp)
# ---------------------------------------------------------------
.Lriemann:
    movsd -8(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    xor %r9d, %r9d

    movsd 0(%rdi), %xmm2
    comisd %xmm0, %xmm2
    setb %al
    comisd %xmm1, %xmm2
    seta %r8b
    and %r8b, %al
    or %al, %r9b

    movsd 0(%rsi), %xmm2
    comisd %xmm0, %xmm2
    setb %al
    comisd %xmm1, %xmm2
    seta %r8b
    and %r8b, %al
    or %al, %r9b

    movsd 32(%rdi), %xmm2
    comisd %xmm0, %xmm2
    setb %al
    comisd %xmm1, %xmm2
    seta %r8b
    and %r8b, %al
    or %al, %r9b

    movsd 32(%rsi), %xmm2
    comisd %xmm0, %xmm2
    setb %al
    comisd %xmm1, %xmm2
    seta %r8b
    and %r8b, %al
    or %al, %r9b

    test %r9b, %r9b
    jz .Lriemann_normal

    xorpd %xmm2, %xmm2
    movsd %xmm2, 0(%rcx)
    movsd %xmm2, 8(%rcx)
    movsd %xmm2, 16(%rcx)
    movsd %xmm2, 24(%rcx)
    movsd %xmm2, 32(%rcx)
    ret

.Lriemann_normal:
    mov %rcx, %r11
    mov %rdx, %r10

    movsd 0(%rdi), %xmm2
    movsd 8(%rdi), %xmm3
    movsd 32(%rdi), %xmm4
    movsd 0(%rsi), %xmm5
    movsd 8(%rsi), %xmm6
    movsd 32(%rsi), %xmm7

    movsd 40(%rdi), %xmm8
    mulsd %xmm4, %xmm8
    divsd %xmm2, %xmm8
    sqrtsd %xmm8, %xmm8

    movsd 40(%rsi), %xmm9
    mulsd %xmm7, %xmm9
    divsd %xmm5, %xmm9
    sqrtsd %xmm9, %xmm9

    movapd %xmm3, %xmm10
    subsd %xmm8, %xmm10
    movapd %xmm6, %xmm11
    subsd %xmm9, %xmm11
    movapd %xmm10, %xmm12
    minsd %xmm11, %xmm12

    movapd %xmm3, %xmm13
    addsd %xmm8, %xmm13
    movapd %xmm6, %xmm14
    addsd %xmm9, %xmm14
    movapd %xmm13, %xmm15
    maxsd %xmm14, %xmm15

    movapd %xmm3, %xmm0
    mulsd %xmm3, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd c_0_5(%rip), %xmm0
    addsd 48(%rdi), %xmm0
    movsd %xmm0, -240(%rbp)

    movsd %xmm2, -272(%rbp)
    movapd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, -264(%rbp)
    movsd 16(%rdi), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -256(%rbp)
    movsd 24(%rdi), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -248(%rbp)

    movapd %xmm6, %xmm0
    mulsd %xmm6, %xmm0
    movsd 16(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    mulsd c_0_5(%rip), %xmm0
    addsd 48(%rsi), %xmm0
    movsd %xmm0, -280(%rbp)

    movsd %xmm5, -312(%rbp)
    movapd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -304(%rbp)
    movsd 16(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -296(%rbp)
    movsd 24(%rsi), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -288(%rbp)

    movapd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, -352(%rbp)
    movapd %xmm0, %xmm1
    movapd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, -344(%rbp)
    movsd 16(%rdi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    movsd 24(%rdi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -240(%rbp), %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, -320(%rbp)

    movapd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -392(%rbp)
    movapd %xmm0, %xmm1
    movapd %xmm1, %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -384(%rbp)
    movsd 16(%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)
    movsd 24(%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    movsd -280(%rbp), %xmm0
    addsd %xmm7, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -360(%rbp)

    test %r10, %r10
    jz .Lriemann_hllc

    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm12
    ja .Lhll_FL
    comisd %xmm0, %xmm15
    jb .Lhll_FR

    movapd %xmm15, %xmm1
    subsd %xmm12, %xmm1
    movapd %xmm15, %xmm8
    mulsd %xmm12, %xmm8

    movsd -352(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    movsd -392(%rbp), %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm9
    movsd -312(%rbp), %xmm10
    subsd -272(%rbp), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm1, %xmm9
    movsd %xmm9, 0(%r11)

    movsd -344(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    movsd -384(%rbp), %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm9
    movsd -304(%rbp), %xmm10
    subsd -264(%rbp), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm1, %xmm9
    movsd %xmm9, 8(%r11)

    movsd -336(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    movsd -376(%rbp), %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm9
    movsd -296(%rbp), %xmm10
    subsd -256(%rbp), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm1, %xmm9
    movsd %xmm9, 16(%r11)

    movsd -328(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    movsd -368(%rbp), %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm9
    movsd -288(%rbp), %xmm10
    subsd -248(%rbp), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm1, %xmm9
    movsd %xmm9, 24(%r11)

    movsd -320(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    movsd -360(%rbp), %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm9
    movsd -280(%rbp), %xmm10
    subsd -240(%rbp), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm1, %xmm9
    movsd %xmm9, 32(%r11)

    jmp .Lriemann_ret

.Lriemann_hllc:
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm12
    jae .Lhll_FL

    movapd %xmm15, %xmm0
    subsd %xmm6, %xmm0
    movapd %xmm5, %xmm9
    mulsd %xmm0, %xmm9
    movapd %xmm5, %xmm1
    mulsd %xmm6, %xmm1
    mulsd %xmm0, %xmm1

    movapd %xmm12, %xmm0
    subsd %xmm3, %xmm0
    movapd %xmm2, %xmm10
    mulsd %xmm0, %xmm10
    movapd %xmm2, %xmm11
    mulsd %xmm3, %xmm11
    mulsd %xmm0, %xmm11

    subsd %xmm11, %xmm1
    addsd %xmm4, %xmm1
    subsd %xmm7, %xmm1

    movapd %xmm9, %xmm0
    subsd %xmm10, %xmm0
    divsd %xmm0, %xmm1

    movapd %xmm12, %xmm13
    subsd %xmm3, %xmm13
    movapd %xmm12, %xmm14
    subsd %xmm1, %xmm14
    movapd %xmm15, %xmm9
    subsd %xmm6, %xmm9
    movapd %xmm15, %xmm10
    subsd %xmm1, %xmm10

    movapd %xmm1, %xmm0
    subsd %xmm3, %xmm0
    mulsd %xmm13, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm4, %xmm0
    movapd %xmm0, %xmm8

    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jae .Lhllc_qsL
    comisd %xmm0, %xmm15
    jae .Lhllc_qsR
    jmp .Lhll_FR

.Lhllc_qsL:
    movsd -272(%rbp), %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, -432(%rbp)
    mulsd %xmm1, %xmm0
    movsd %xmm0, -424(%rbp)
    movsd -256(%rbp), %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, -416(%rbp)
    movsd -248(%rbp), %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, -408(%rbp)
    movsd -240(%rbp), %xmm0
    mulsd %xmm13, %xmm0
    divsd %xmm14, %xmm0
    movapd %xmm8, %xmm9
    mulsd %xmm1, %xmm9
    movapd %xmm4, %xmm10
    mulsd %xmm3, %xmm10
    subsd %xmm10, %xmm9
    divsd %xmm14, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, -400(%rbp)

    movsd -352(%rbp), %xmm0
    movsd -432(%rbp), %xmm9
    subsd -272(%rbp), %xmm9
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 0(%r11)

    movsd -344(%rbp), %xmm0
    movsd -424(%rbp), %xmm9
    subsd -264(%rbp), %xmm9
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%r11)

    movsd -336(%rbp), %xmm0
    movsd -416(%rbp), %xmm9
    subsd -256(%rbp), %xmm9
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 16(%r11)

    movsd -328(%rbp), %xmm0
    movsd -408(%rbp), %xmm9
    subsd -248(%rbp), %xmm9
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 24(%r11)

    movsd -320(%rbp), %xmm0
    movsd -400(%rbp), %xmm9
    subsd -240(%rbp), %xmm9
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 32(%r11)

    jmp .Lriemann_ret

.Lhllc_qsR:
    movsd -312(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, -432(%rbp)
    mulsd %xmm1, %xmm0
    movsd %xmm0, -424(%rbp)
    movsd -296(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, -416(%rbp)
    movsd -288(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, -408(%rbp)
    movsd -280(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    divsd %xmm10, %xmm0
    movapd %xmm8, %xmm11
    mulsd %xmm1, %xmm11
    movapd %xmm7, %xmm13
    mulsd %xmm6, %xmm13
    subsd %xmm13, %xmm11
    divsd %xmm10, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm0, -400(%rbp)

    movsd -392(%rbp), %xmm0
    movsd -432(%rbp), %xmm9
    subsd -312(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 0(%r11)

    movsd -384(%rbp), %xmm0
    movsd -424(%rbp), %xmm9
    subsd -304(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%r11)

    movsd -376(%rbp), %xmm0
    movsd -416(%rbp), %xmm9
    subsd -296(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 16(%r11)

    movsd -368(%rbp), %xmm0
    movsd -408(%rbp), %xmm9
    subsd -288(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 24(%r11)

    movsd -360(%rbp), %xmm0
    movsd -400(%rbp), %xmm9
    subsd -280(%rbp), %xmm9
    mulsd %xmm15, %xmm9
    addsd %xmm9, %xmm0
    movsd %xmm0, 32(%r11)

    jmp .Lriemann_ret

.Lhll_FL:
    movsd -352(%rbp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lriemann_ret

.Lhll_FR:
    movsd -392(%rbp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -384(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -376(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -368(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lriemann_ret

.Lriemann_ret:
    ret

    .size spark_faceflux, . - spark_faceflux
