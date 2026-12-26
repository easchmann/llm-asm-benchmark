/* ni_faceflux: WENO reconstruction + HLL/HLLC Riemann flux with hybrid
   shock handling and artificial viscosity. */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
c_13_12:  .double 1.0833333333333333
c_1_4:    .double 0.25
c_eps:    .double 1e-36
c_tiny_b: .double 1e-99
c_0_85:   .double 0.85
c_0_1:    .double 0.1
c_0_75:   .double 0.75
c_0_5:    .double 0.5
c_1_0:    .double 1.0
c_1_6:    .double 0.16666666666666666
c_2:      .double 2.0
c_3:      .double 3.0
c_4:      .double 4.0
c_5:      .double 5.0
c_7:      .double 7.0
c_11:     .double 11.0
c_0_6:    .double 0.6
c_0_3:    .double 0.3

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function
ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          /* n */
    mov %rsi, %r13           /* q */
    mov %rdx, %r14            /* shock */
    mov %rcx, %rbx              /* hybrid */
    mov %r8,  %r15                /* flux */

    movsd %xmm0, %xmm8        /* tiny */
    movsd %xmm1, %xmm9         /* smalldens */
    movsd %xmm2, %xmm10          /* smallpres */
    movsd %xmm3, %xmm11            /* cvisc */

    sub $512, %rsp
    mov %rsp, %rbp             /* scratch base */

    mov %r12, %rax
    add $2, %rax
    mov %rax, %rcx
    imul $112, %rax
    sub %rax, %rsp
    mov %rsp, %r9               /* WR_base */
    imul $56, %rcx
    mov %r9, %r10
    add %rcx, %r10                /* WL_base */

/* ================= Loop A: flattening + reconstruction ================= */
    mov %r13, %r11
    add $112, %r11
    mov %r9, %rdi
    mov %r10, %rsi
    mov %r12, %rcx
    add $2, %rcx

LoopA:
    test %rcx, %rcx
    jz LoopA_end

    /* --- flattening coefficient xi --- */
    movsd 88(%r11), %xmm0
    movsd -24(%r11), %xmm1
    subsd %xmm1, %xmm0
    andpd abs_mask(%rip), %xmm0
    movsd 144(%r11), %xmm1
    movsd -80(%r11), %xmm2
    subsd %xmm2, %xmm1
    andpd abs_mask(%rip), %xmm1
    maxsd c_tiny_b(%rip), %xmm1
    movsd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    movsd 40(%r11), %xmm4
    mulsd 32(%r11), %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5

    movsd 64(%r11), %xmm7
    movsd 8(%r11), %xmm0
    comisd %xmm0, %xmm7
    jb Xi_Formula
    movsd c_1_0(%rip), %xmm0
    movsd %xmm0, 184(%rbp)
    jmp Xi_Done
Xi_Formula:
    movsd c_0_85(%rip), %xmm0
    subsd %xmm3, %xmm0
    divsd c_0_1(%rip), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd c_1_0(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd c_0_75(%rip), %xmm1
    subsd %xmm5, %xmm1
    divsd c_0_5(%rip), %xmm1
    movsd c_1_0(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd c_1_0(%rip), %xmm2
    minsd %xmm2, %xmm0
    movsd %xmm0, 184(%rbp)
Xi_Done:

    xor %r8, %r8
VarLoop:
    cmp $56, %r8
    jge VarLoop_end

    /* b1 */
    movsd -56(%r11,%r8), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd -112(%r11,%r8), %xmm1
    subsd %xmm0, %xmm1
    movsd (%r11,%r8), %xmm0
    addsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    mulsd c_13_12(%rip), %xmm1

    movsd -56(%r11,%r8), %xmm2
    mulsd c_4(%rip), %xmm2
    movsd -112(%r11,%r8), %xmm0
    subsd %xmm2, %xmm0
    movsd (%r11,%r8), %xmm2
    mulsd c_3(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0
    mulsd c_1_4(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 0(%rbp)

    /* b2 */
    movsd (%r11,%r8), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd -56(%r11,%r8), %xmm1
    subsd %xmm0, %xmm1
    movsd 56(%r11,%r8), %xmm0
    addsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    mulsd c_13_12(%rip), %xmm1

    movsd -56(%r11,%r8), %xmm0
    movsd 56(%r11,%r8), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0
    mulsd c_1_4(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rbp)

    /* b3 */
    movsd 56(%r11,%r8), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd (%r11,%r8), %xmm1
    subsd %xmm0, %xmm1
    movsd 112(%r11,%r8), %xmm0
    addsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    mulsd c_13_12(%rip), %xmm1

    movsd (%r11,%r8), %xmm0
    mulsd c_3(%rip), %xmm0
    movsd 56(%r11,%r8), %xmm2
    mulsd c_4(%rip), %xmm2
    subsd %xmm2, %xmm0
    movsd 112(%r11,%r8), %xmm2
    addsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0
    mulsd c_1_4(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%rbp)

    /* tau, c1,c2,c3 */
    movsd 0(%rbp), %xmm0
    movsd 16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    andpd abs_mask(%rip), %xmm0
    movsd %xmm0, 24(%rbp)

    movsd 0(%rbp), %xmm0
    addsd c_eps(%rip), %xmm0
    movsd 24(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd c_1_0(%rip), %xmm1
    movsd %xmm1, 32(%rbp)

    movsd 8(%rbp), %xmm0
    addsd c_eps(%rip), %xmm0
    movsd 24(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd c_1_0(%rip), %xmm1
    movsd %xmm1, 40(%rbp)

    movsd 16(%rbp), %xmm0
    addsd c_eps(%rip), %xmm0
    movsd 24(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd c_1_0(%rip), %xmm1
    movsd %xmm1, 48(%rbp)

    /* r1,r2,r3 */
    movsd -112(%r11,%r8), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd -56(%r11,%r8), %xmm1
    mulsd c_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd (%r11,%r8), %xmm1
    mulsd c_11(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, 56(%rbp)

    movsd (%r11,%r8), %xmm0
    mulsd c_5(%rip), %xmm0
    movsd 56(%r11,%r8), %xmm1
    mulsd c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -56(%r11,%r8), %xmm1
    subsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, 64(%rbp)

    movsd (%r11,%r8), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd 56(%r11,%r8), %xmm1
    mulsd c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 112(%r11,%r8), %xmm1
    subsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, 72(%rbp)

    /* right weights */
    movsd 32(%rbp), %xmm0
    mulsd c_0_1(%rip), %xmm0
    movsd %xmm0, 80(%rbp)
    movsd 40(%rbp), %xmm1
    mulsd c_0_6(%rip), %xmm1
    movsd %xmm1, 88(%rbp)
    movsd 48(%rbp), %xmm2
    mulsd c_0_3(%rip), %xmm2
    movsd %xmm2, 96(%rbp)
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, 104(%rbp)

    movsd 80(%rbp), %xmm0
    mulsd 56(%rbp), %xmm0
    movsd 88(%rbp), %xmm1
    mulsd 64(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 96(%rbp), %xmm1
    mulsd 72(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 104(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 112(%rbp)

    /* l1,l2,l3 */
    movsd -56(%r11,%r8), %xmm0
    mulsd c_5(%rip), %xmm0
    movsd (%r11,%r8), %xmm1
    mulsd c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -112(%r11,%r8), %xmm1
    subsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, 120(%rbp)

    movsd -56(%r11,%r8), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd (%r11,%r8), %xmm1
    mulsd c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 56(%r11,%r8), %xmm1
    subsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, 128(%rbp)

    movsd (%r11,%r8), %xmm0
    mulsd c_11(%rip), %xmm0
    movsd 56(%r11,%r8), %xmm1
    mulsd c_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 112(%r11,%r8), %xmm1
    mulsd c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, 136(%rbp)

    /* left weights */
    movsd 32(%rbp), %xmm0
    mulsd c_0_3(%rip), %xmm0
    movsd %xmm0, 144(%rbp)
    movsd 40(%rbp), %xmm1
    mulsd c_0_6(%rip), %xmm1
    movsd %xmm1, 152(%rbp)
    movsd 48(%rbp), %xmm2
    mulsd c_0_1(%rip), %xmm2
    movsd %xmm2, 160(%rbp)
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, 168(%rbp)

    movsd 144(%rbp), %xmm0
    mulsd 120(%rbp), %xmm0
    movsd 152(%rbp), %xmm1
    mulsd 128(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 160(%rbp), %xmm1
    mulsd 136(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 168(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 176(%rbp)

    /* mix with xi */
    movsd 184(%rbp), %xmm0
    movsd 112(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd c_1_0(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd (%r11,%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 192(%rbp)

    movsd 184(%rbp), %xmm0
    movsd 176(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd c_1_0(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd (%r11,%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 200(%rbp)

    /* monotonicity */
    movsd 192(%rbp), %xmm0
    movsd (%r11,%r8), %xmm1
    subsd %xmm1, %xmm0
    movsd (%r11,%r8), %xmm2
    movsd 200(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm0
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm0
    jbe Mono_Flat
    jmp Mono_Done
Mono_Flat:
    movsd (%r11,%r8), %xmm0
    movsd %xmm0, 192(%rbp)
    movsd %xmm0, 200(%rbp)
Mono_Done:

    movsd 192(%rbp), %xmm0
    movsd %xmm0, (%rdi,%r8)
    movsd 200(%rbp), %xmm0
    movsd %xmm0, (%rsi,%r8)

    add $8, %r8
    jmp VarLoop
VarLoop_end:

    movsd (%rdi), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rdi)
    movsd (%rsi), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rsi)
    movsd 32(%rdi), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rdi)
    movsd 32(%rsi), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rsi)

    add $56, %r11
    add $56, %rdi
    add $56, %rsi
    dec %rcx
    jmp LoopA
LoopA_end:

/* ================= Loop B: faces ================= */
    mov %r9, %r11
    mov %r10, %rsi
    add $56, %rsi
    mov %r15, %rdi
    mov %r14, %rdx
    mov %r13, %r8
    add $112, %r8
    mov %r12, %rcx
    add $1, %rcx

LoopB:
    test %rcx, %rcx
    jz LoopB_end

    movsd (%r11), %xmm0
    movsd (%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r11), %xmm2
    movsd 32(%rsi), %xmm3
    minsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    comisd %xmm8, %xmm0
    jb Face_Zero

    /* --- Left state --- */
    movsd 0(%r11), %xmm0
    movsd 8(%r11), %xmm1
    movsd 16(%r11), %xmm2
    movsd 24(%r11), %xmm3
    movsd 32(%r11), %xmm4
    movsd 40(%r11), %xmm5
    movsd 48(%r11), %xmm6

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, 176(%rbp)

    movsd %xmm0, 0(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 8(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rbp)

    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm7
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm7
    mulsd %xmm0, %xmm7
    mulsd c_0_5(%rip), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 32(%rbp)

    movsd 8(%rbp), %xmm7
    movsd %xmm7, 80(%rbp)
    movsd 8(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 88(%rbp)
    movsd 16(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 96(%rbp)
    movsd 24(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 104(%rbp)
    movsd 32(%rbp), %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 112(%rbp)

    movsd %xmm1, %xmm7
    movsd 176(%rbp), %xmm12
    subsd %xmm12, %xmm7
    movsd %xmm7, 288(%rbp)
    movsd %xmm1, %xmm7
    addsd %xmm12, %xmm7
    movsd %xmm7, 296(%rbp)

    /* --- Right state --- */
    movsd 0(%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    movsd 24(%rsi), %xmm3
    movsd 32(%rsi), %xmm4
    movsd 40(%rsi), %xmm5
    movsd 48(%rsi), %xmm6

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, 184(%rbp)

    movsd %xmm0, 40(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 48(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 56(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 64(%rbp)

    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm7
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm7
    mulsd %xmm0, %xmm7
    mulsd c_0_5(%rip), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 72(%rbp)

    movsd 48(%rbp), %xmm7
    movsd %xmm7, 120(%rbp)
    movsd 48(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 128(%rbp)
    movsd 56(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 136(%rbp)
    movsd 64(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 144(%rbp)
    movsd 72(%rbp), %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 152(%rbp)

    movsd %xmm1, %xmm7
    movsd 184(%rbp), %xmm12
    subsd %xmm12, %xmm7
    movsd %xmm7, 304(%rbp)
    movsd %xmm1, %xmm7
    addsd %xmm12, %xmm7
    movsd %xmm7, 312(%rbp)

    movsd 288(%rbp), %xmm0
    movsd 304(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 160(%rbp)

    movsd 296(%rbp), %xmm0
    movsd 312(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 168(%rbp)

    cmp $0, %rbx
    je HLLC_branch
    mov (%rdx), %rax
    or 8(%rdx), %rax
    je HLLC_branch
    jmp HLLShock_branch

HLLShock_branch:
    movsd 160(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja ShockUseL
    movsd 168(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb ShockUseR

    movsd 168(%rbp), %xmm2
    movsd 160(%rbp), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5

    xor %eax, %eax
ShockAvgLoop:
    cmp $40, %rax
    jge ShockAvgDone
    movsd 80(%rbp,%rax), %xmm6
    mulsd %xmm2, %xmm6
    movsd 120(%rbp,%rax), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd 40(%rbp,%rax), %xmm7
    movsd 0(%rbp,%rax), %xmm12
    subsd %xmm12, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, (%rdi,%rax)
    add $8, %rax
    jmp ShockAvgLoop
ShockAvgDone:
    jmp Face_Visc

ShockUseL:
    movsd 80(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 88(%rbp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 96(%rbp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 104(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 112(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp Face_Visc

ShockUseR:
    movsd 120(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 128(%rbp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 136(%rbp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 144(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 152(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp Face_Visc

HLLC_branch:
    movsd 160(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae HLLC_UseL
    movsd 168(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb HLLC_UseR

    movsd 0(%r11), %xmm2
    movsd 8(%r11), %xmm3
    movsd 160(%rbp), %xmm4
    movsd %xmm4, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 192(%rbp)

    movsd 0(%rsi), %xmm2
    movsd 8(%rsi), %xmm3
    movsd 168(%rbp), %xmm4
    movsd %xmm4, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 200(%rbp)

    movsd 200(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd 192(%rbp), %xmm1
    movsd 8(%r11), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    subsd %xmm1, %xmm0
    movsd 200(%rbp), %xmm1
    movsd 192(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 208(%rbp)

    movsd 208(%rbp), %xmm1
    movsd 8(%r11), %xmm2
    subsd %xmm2, %xmm1
    movsd 192(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 32(%r11), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 216(%rbp)

    movsd 208(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae HLLC_Star_Left
    jmp HLLC_Star_Right

HLLC_Star_Left:
    movsd 160(%rbp), %xmm0
    movsd %xmm0, 264(%rbp)
    movsd 8(%r11), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 272(%rbp)
    movsd 264(%rbp), %xmm2
    movsd 208(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, 280(%rbp)

    movsd 0(%r11), %xmm4
    mulsd 272(%rbp), %xmm4
    divsd 280(%rbp), %xmm4
    movsd %xmm4, 224(%rbp)

    movsd 224(%rbp), %xmm0
    mulsd 208(%rbp), %xmm0
    movsd %xmm0, 232(%rbp)

    movsd 224(%rbp), %xmm0
    mulsd 16(%r11), %xmm0
    movsd %xmm0, 240(%rbp)

    movsd 224(%rbp), %xmm0
    mulsd 24(%r11), %xmm0
    movsd %xmm0, 248(%rbp)

    movsd 32(%rbp), %xmm0
    mulsd 272(%rbp), %xmm0
    movsd 216(%rbp), %xmm1
    mulsd 208(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1
    movsd 8(%r11), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    divsd 280(%rbp), %xmm0
    movsd %xmm0, 256(%rbp)

    movsd 264(%rbp), %xmm7
    xor %eax, %eax
HLLC_L_Combine:
    cmp $40, %rax
    jge HLLC_Combine_Done
    movsd 224(%rbp,%rax), %xmm0
    movsd 0(%rbp,%rax), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    movsd 80(%rbp,%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax)
    add $8, %rax
    jmp HLLC_L_Combine
HLLC_Combine_Done:
    jmp Face_Visc

HLLC_Star_Right:
    movsd 168(%rbp), %xmm0
    movsd %xmm0, 264(%rbp)
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 272(%rbp)
    movsd 264(%rbp), %xmm2
    movsd 208(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, 280(%rbp)

    movsd 0(%rsi), %xmm4
    mulsd 272(%rbp), %xmm4
    divsd 280(%rbp), %xmm4
    movsd %xmm4, 224(%rbp)

    movsd 224(%rbp), %xmm0
    mulsd 208(%rbp), %xmm0
    movsd %xmm0, 232(%rbp)

    movsd 224(%rbp), %xmm0
    mulsd 16(%rsi), %xmm0
    movsd %xmm0, 240(%rbp)

    movsd 224(%rbp), %xmm0
    mulsd 24(%rsi), %xmm0
    movsd %xmm0, 248(%rbp)

    movsd 72(%rbp), %xmm0
    mulsd 272(%rbp), %xmm0
    movsd 216(%rbp), %xmm1
    mulsd 208(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    divsd 280(%rbp), %xmm0
    movsd %xmm0, 256(%rbp)

    movsd 264(%rbp), %xmm7
    xor %eax, %eax
HLLC_R_Combine:
    cmp $40, %rax
    jge HLLC_Combine_Done2
    movsd 224(%rbp,%rax), %xmm0
    movsd 40(%rbp,%rax), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    movsd 120(%rbp,%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax)
    add $8, %rax
    jmp HLLC_R_Combine
HLLC_Combine_Done2:
    jmp Face_Visc

HLLC_UseL:
    movsd 80(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 88(%rbp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 96(%rbp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 104(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 112(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp Face_Visc

HLLC_UseR:
    movsd 120(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 128(%rbp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 136(%rbp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 144(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 152(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp Face_Visc

Face_Zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)

Face_Visc:
    movsd 0(%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 48(%r8), %xmm4

    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    mulsd c_0_5(%rip), %xmm5
    addsd %xmm4, %xmm5

    movsd %xmm0, 0(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 8(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rbp)
    movsd %xmm5, 32(%rbp)

    movsd 56(%r8), %xmm0
    movsd 64(%r8), %xmm1
    movsd 72(%r8), %xmm2
    movsd 80(%r8), %xmm3
    movsd 104(%r8), %xmm4

    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    mulsd c_0_5(%rip), %xmm5
    addsd %xmm4, %xmm5

    movsd %xmm0, 40(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 48(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 56(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 64(%rbp)
    movsd %xmm5, 72(%rbp)

    movsd 8(%r8), %xmm0
    movsd 64(%r8), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 80(%rbp)

    xor %eax, %eax
ViscLoop:
    cmp $40, %rax
    jge ViscDone
    movsd (%rdi,%rax), %xmm0
    movsd 0(%rbp,%rax), %xmm1
    movsd 40(%rbp,%rax), %xmm2
    subsd %xmm2, %xmm1
    mulsd 80(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax)
    add $8, %rax
    jmp ViscLoop
ViscDone:

    add $56, %r11
    add $56, %rsi
    add $40, %rdi
    add $8, %rdx
    add $56, %r8
    dec %rcx
    jmp LoopB
LoopB_end:

    mov %r12, %rax
    add $2, %rax
    imul $112, %rax
    add $512, %rax
    add %rax, %rsp

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size ni_faceflux, .-ni_faceflux
