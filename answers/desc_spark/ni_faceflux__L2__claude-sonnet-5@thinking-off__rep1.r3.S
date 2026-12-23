/* ni_faceflux: x86-64 AT&T syntax, SSE2 implementation */
.globl ni_faceflux
.text

.section .rodata
.align 16
.Lmaskabs: .quad 0x7fffffffffffffff, 0x0000000000000000
.align 8
.Leta:     .double 1e-99
.Lc085:    .double 0.85
.Lc075:    .double 0.75
.Linv010:  .double 10.0
.Linv050:  .double 2.0
.Lone:     .double 1.0
.Lc_1_3:   .double 0.3333333333333333
.Lc_7_6:   .double 1.1666666666666667
.Lc_11_6:  .double 1.8333333333333333
.Lc_m1_6:  .double -0.16666666666666666
.Lc_5_6:   .double 0.8333333333333334
.Lc_13_12: .double 1.0833333333333333
.Lc_1_4:   .double 0.25
.Lc3:      .double 3.0
.Lc4:      .double 4.0
.Leps36:   .double 1e-36
.Lc_0_1:   .double 0.1
.Lc_0_6:   .double 0.6
.Lc_0_3:   .double 0.3
.Lhalf:    .double 0.5

.text

/* Global q pointer kept in r15 throughout (callee-saved, never touched by
   riemann/visc_add/compute_F internal bodies except via explicit save/restore). */

/* celladdr: rax(in)=cell index -> rax(out)=&q[7*(cell+3)]; q base in r15 */
celladdr:
    addq $3, %rax
    imulq $7, %rax, %rax
    leaq (%r15,%rax,8), %rax
    ret

/* flatten(rdi=cell C) -> xmm0=f_C ; q pointer in r15 */
flatten:
    push %rbx
    push %r10
    movq %rdi, %rbx

    movq %rbx, %rax
    call celladdr
    movq %rax, %r10

    movq %rbx, %rax
    incq %rax
    call celladdr
    movsd 32(%rax), %xmm1

    movq %rbx, %rax
    decq %rax
    call celladdr
    movsd 32(%rax), %xmm2

    movsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
    andpd .Lmaskabs(%rip), %xmm0

    movq %rbx, %rax
    addq $2, %rax
    call celladdr
    movsd 32(%rax), %xmm4

    movq %rbx, %rax
    subq $2, %rax
    call celladdr
    movsd 32(%rax), %xmm5

    subsd %xmm5, %xmm4
    andpd .Lmaskabs(%rip), %xmm4
    movsd .Leta(%rip), %xmm6
    maxsd %xmm4, %xmm6

    movsd %xmm0, %xmm7
    divsd %xmm6, %xmm7

    movsd 24(%r10), %xmm8
    movsd 32(%r10), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm0, %xmm10
    divsd %xmm8, %xmm10

    movsd .Lc085(%rip), %xmm11
    subsd %xmm7, %xmm11
    mulsd .Linv010(%rip), %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    movsd .Lone(%rip), %xmm12
    minsd %xmm12, %xmm11

    movsd .Lc075(%rip), %xmm13
    subsd %xmm10, %xmm13
    mulsd .Linv050(%rip), %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    movsd .Lone(%rip), %xmm14
    minsd %xmm14, %xmm13
    maxsd %xmm11, %xmm13

    movq %rbx, %rax
    incq %rax
    call celladdr
    movsd 8(%rax), %xmm0
    movsd 8(%r10), %xmm1
    comisd %xmm1, %xmm0
    jae .Lflat_one
    movsd %xmm13, %xmm0
    jmp .Lflat_ret
.Lflat_one:
    movsd .Lone(%rip), %xmm0
.Lflat_ret:
    pop %r10
    pop %rbx
    ret

/* reconstruct_both(rdi=cell C, rsi=outPlus[7], rdx=outMinus[7]); q ptr r15 */
reconstruct_both:
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $232, %rsp

    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13

    movq %rbx, %rdi
    call flatten
    movsd %xmm0, 0(%rsp)

    xorl %r14d, %r14d
.Lrb_loop:
    cmpl $7, %r14d
    jge .Lrb_done

    movq %rbx, %rax
    subq $2, %rax
    call celladdr
    movq %r14, %rcx
    movsd (%rax,%rcx,8), %xmm0

    movq %rbx, %rax
    decq %rax
    call celladdr
    movq %r14, %rcx
    movsd (%rax,%rcx,8), %xmm1

    movq %rbx, %rax
    call celladdr
    movq %r14, %rcx
    movsd (%rax,%rcx,8), %xmm2

    movq %rbx, %rax
    incq %rax
    call celladdr
    movq %r14, %rcx
    movsd (%rax,%rcx,8), %xmm3

    movq %rbx, %rax
    addq $2, %rax
    call celladdr
    movq %r14, %rcx
    movsd (%rax,%rcx,8), %xmm4

    movsd %xmm0, 8(%rsp)
    movsd %xmm1, 16(%rsp)
    movsd %xmm2, 24(%rsp)
    movsd %xmm3, 32(%rsp)
    movsd %xmm4, 40(%rsp)

    movsd 8(%rsp), %xmm0
    mulsd .Lc_1_3(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd .Lc_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd .Lc_11_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)

    movsd 16(%rsp), %xmm0
    mulsd .Lc_m1_6(%rip), %xmm0
    movsd 24(%rsp), %xmm1
    mulsd .Lc_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd .Lc_1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)

    movsd 24(%rsp), %xmm0
    mulsd .Lc_1_3(%rip), %xmm0
    movsd 32(%rsp), %xmm1
    mulsd .Lc_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd .Lc_m1_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)

    movsd 8(%rsp), %xmm0
    mulsd .Lc_m1_6(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd .Lc_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd .Lc_1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)

    movsd 16(%rsp), %xmm0
    mulsd .Lc_1_3(%rip), %xmm0
    movsd 24(%rsp), %xmm1
    mulsd .Lc_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd .Lc_m1_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 80(%rsp)

    movsd 24(%rsp), %xmm0
    mulsd .Lc_11_6(%rip), %xmm0
    movsd 32(%rsp), %xmm1
    mulsd .Lc_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd .Lc_1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)

    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    movsd 24(%rsp), %xmm2
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    mulsd .Lc_13_12(%rip), %xmm3
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    mulsd .Lc4(%rip), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd .Lc3(%rip), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm4, %xmm4
    mulsd .Lc_1_4(%rip), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 96(%rsp)

    movsd 16(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    mulsd .Lc_13_12(%rip), %xmm3
    movsd %xmm0, %xmm4
    subsd %xmm2, %xmm4
    mulsd %xmm4, %xmm4
    mulsd .Lc_1_4(%rip), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 104(%rsp)

    movsd 24(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    movsd 40(%rsp), %xmm2
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3
    subsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    mulsd .Lc_13_12(%rip), %xmm3
    movsd %xmm0, %xmm4
    mulsd .Lc3(%rip), %xmm4
    movsd %xmm1, %xmm5
    mulsd .Lc4(%rip), %xmm5
    subsd %xmm5, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm4, %xmm4
    mulsd .Lc_1_4(%rip), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 112(%rsp)

    movsd 96(%rsp), %xmm0
    movsd 112(%rsp), %xmm1
    subsd %xmm1, %xmm0
    andpd .Lmaskabs(%rip), %xmm0
    movsd %xmm0, 120(%rsp)

    movsd .Leps36(%rip), %xmm7

    movsd 96(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lc_0_1(%rip), %xmm1
    movsd %xmm1, 128(%rsp)

    movsd 104(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lc_0_6(%rip), %xmm1
    movsd %xmm1, 136(%rsp)

    movsd 112(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lc_0_3(%rip), %xmm1
    movsd %xmm1, 144(%rsp)

    movsd 128(%rsp), %xmm0
    addsd 136(%rsp), %xmm0
    addsd 144(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)

    movsd 128(%rsp), %xmm0
    divsd 152(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    divsd 152(%rsp), %xmm1
    mulsd 56(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    divsd 152(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    addsd %xmm1, %xmm0

    movsd 0(%rsp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd .Lone(%rip), %xmm4
    subsd %xmm2, %xmm4
    movsd 24(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 160(%rsp)

    movsd 96(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lc_0_3(%rip), %xmm1
    movsd %xmm1, 168(%rsp)

    movsd 104(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lc_0_6(%rip), %xmm1
    movsd %xmm1, 176(%rsp)

    movsd 112(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lc_0_1(%rip), %xmm1
    movsd %xmm1, 184(%rsp)

    movsd 168(%rsp), %xmm0
    addsd 176(%rsp), %xmm0
    addsd 184(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)

    movsd 168(%rsp), %xmm0
    divsd 192(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    divsd 192(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 184(%rsp), %xmm1
    divsd 192(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    addsd %xmm1, %xmm0

    movsd 0(%rsp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd .Lone(%rip), %xmm4
    subsd %xmm2, %xmm4
    movsd 24(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 200(%rsp)

    movsd 160(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm1, %xmm3
    movsd 200(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm2
    ja .Lrb_keep
    movsd %xmm1, 160(%rsp)
    movsd %xmm1, 200(%rsp)
.Lrb_keep:
    movq %r14, %rcx
    movsd 160(%rsp), %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, (%r13,%rcx,8)

    incl %r14d
    jmp .Lrb_loop

.Lrb_done:
    add $232, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

/* reconstruct_plus(rdi=cell, rsi=outPlus[7]) : discards minus output */
reconstruct_plus:
    push %rbx
    sub $64, %rsp
    movq %rsi, %rbx
    movq %rdi, %rdi
    movq %rbx, %rsi
    leaq 0(%rsp), %rdx
    call reconstruct_both
    add $64, %rsp
    pop %rbx
    ret

/* reconstruct_minus(rdi=cell, rsi=outMinus[7]) : discards plus output */
reconstruct_minus:
    push %rbx
    sub $64, %rsp
    movq %rsi, %rbx
    leaq 0(%rsp), %rsi
    movq %rbx, %rdx
    call reconstruct_both
    add $64, %rsp
    pop %rbx
    ret

/* compute_F(rdi = in ptr: rho,u,v,w,p,E (6 doubles), rsi = out ptr (5 doubles)) */
compute_F:
    movsd 0(%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    movsd 32(%rdi), %xmm4
    movsd 40(%rdi), %xmm5

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 0(%rsi)

    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rsi)

    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rsi)

    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rsi)

    movsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%rsi)
    ret

/* riemann(rdi=VL,rsi=VR,rdx=out,rcx=H,r8=hybrid,xmm0=tiny)
   NOTE: does not touch r15 (q pointer) - uses rbx,r9-r13 for locals */
riemann:
    push %rbx
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13
    sub $504, %rsp

    movq %rdi, %rbx
    movq %rsi, %r9
    movq %rdx, %r10
    movq %rcx, %r11
    movq %r8,  %r12
    movsd %xmm0, 0(%rsp)

    movsd 0(%rbx), %xmm0
    movsd 0(%r9), %xmm1
    movsd 32(%rbx), %xmm2
    movsd 32(%r9), %xmm3

    movsd 0(%rsp), %xmm4
    xorpd %xmm5, %xmm5
    movq $0, %r13

    movsd %xmm0, %xmm6
    comisd %xmm5, %xmm6
    jbe .Lr_chk1
    comisd %xmm4, %xmm6
    jae .Lr_chk1
    movq $1, %r13
.Lr_chk1:
    movsd %xmm1, %xmm6
    comisd %xmm5, %xmm6
    jbe .Lr_chk2
    comisd %xmm4, %xmm6
    jae .Lr_chk2
    movq $1, %r13
.Lr_chk2:
    movsd %xmm2, %xmm6
    comisd %xmm5, %xmm6
    jbe .Lr_chk3
    comisd %xmm4, %xmm6
    jae .Lr_chk3
    movq $1, %r13
.Lr_chk3:
    movsd %xmm3, %xmm6
    comisd %xmm5, %xmm6
    jbe .Lr_chk4
    comisd %xmm4, %xmm6
    jae .Lr_chk4
    movq $1, %r13
.Lr_chk4:
    cmpq $1, %r13
    jne .Lr_proceed
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r10)
    movsd %xmm0, 8(%r10)
    movsd %xmm0, 16(%r10)
    movsd %xmm0, 24(%r10)
    movsd %xmm0, 32(%r10)
    jmp .Lr_ret

.Lr_proceed:
    movsd 0(%rbx), %xmm0
    movsd 8(%rbx), %xmm1
    movsd 16(%rbx), %xmm2
    movsd 24(%rbx), %xmm3
    movsd 32(%rbx), %xmm4
    movsd 40(%rbx), %xmm5
    movsd 48(%rbx), %xmm6
    movsd %xmm0, 8(%rsp)
    movsd %xmm1, 16(%rsp)
    movsd %xmm2, 24(%rsp)
    movsd %xmm3, 32(%rsp)
    movsd %xmm4, 40(%rsp)
    movsd %xmm5, 48(%rsp)
    movsd %xmm6, 56(%rsp)

    movsd 0(%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    movsd 32(%r9), %xmm4
    movsd 40(%r9), %xmm5
    movsd 48(%r9), %xmm6
    movsd %xmm0, 64(%rsp)
    movsd %xmm1, 72(%rsp)
    movsd %xmm2, 80(%rsp)
    movsd %xmm3, 88(%rsp)
    movsd %xmm4, 96(%rsp)
    movsd %xmm5, 104(%rsp)
    movsd %xmm6, 112(%rsp)

    /* a_L^2 = gamma_L p_L / rho_L */
    movsd 48(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    divsd 8(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)   /* c_L */

    movsd 104(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    divsd 64(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)   /* c_R */

    movsd 16(%rsp), %xmm0
    movsd %xmm0, %xmm1
    subsd 120(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd %xmm2, %xmm3
    subsd 128(%rsp), %xmm3
    minsd %xmm3, %xmm1
    movsd %xmm1, 136(%rsp)   /* S_L */

    movsd %xmm0, %xmm4
    addsd 120(%rsp), %xmm4
    movsd %xmm2, %xmm5
    addsd 128(%rsp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 144(%rsp)   /* S_R */

    /* E_L */
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 56(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)   /* E_L */

    /* E_R */
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)   /* E_R */

    /* S_L - u_L, S_R - u_R */
    movsd 136(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)   /* S_L - u_L */
    movsd 144(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)   /* S_R - u_R */

    /* q* numerator: rho_R u_R (S_R-u_R) - rho_L u_L (S_L-u_L) + p_L - p_R */
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    mulsd 168(%rsp), %xmm1
    subsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    subsd 96(%rsp), %xmm0
    /* denom: rho_R (S_R-u_R) - rho_L (S_L-u_L) */
    movsd 64(%rsp), %xmm1
    mulsd 176(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    mulsd 168(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 184(%rsp)   /* q* */

    /* p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L */
    movsd 184(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd 168(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)   /* p* */

    /* D_L = S_L - q*, D_R = S_R - q* */
    movsd 136(%rsp), %xmm0
    subsd 184(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)   /* D_L */
    movsd 144(%rsp), %xmm0
    subsd 184(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)   /* D_R */

    /* F_L */
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 416(%rsp)
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 424(%rsp)
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 432(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)
    leaq 400(%rsp), %rdi
    leaq 240(%rsp), %rsi
    call compute_F

    /* F_R */
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 416(%rsp)
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 424(%rsp)
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 432(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)
    leaq 400(%rsp), %rdi
    leaq 280(%rsp), %rsi
    call compute_F

    /* U*_L: rho*N/D, (rho*N/D)*q*, rho*v*N/D, rho*w*N/D, (E*N+p**q*-p*u)/D  for L */
    movsd 8(%rsp), %xmm0
    mulsd 168(%rsp), %xmm0
    divsd 200(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)   /* rhostar_L */

    movsd %xmm0, %xmm1
    mulsd 184(%rsp), %xmm1
    movsd %xmm1, 328(%rsp)

    movsd %xmm0, %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 336(%rsp)

    movsd %xmm0, %xmm1
    mulsd 32(%rsp), %xmm1
    movsd %xmm1, 344(%rsp)

    movsd 152(%rsp), %xmm0
    mulsd 168(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    mulsd 184(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 200(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)

    /* U*_R */
    movsd 64(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0
    divsd 208(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)   /* rhostar_R */

    movsd %xmm0, %xmm1
    mulsd 184(%rsp), %xmm1
    movsd %xmm1, 368(%rsp)

    movsd %xmm0, %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 376(%rsp)

    movsd %xmm0, %xmm1
    mulsd 88(%rsp), %xmm1
    movsd %xmm1, 384(%rsp)

    movsd 160(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    mulsd 184(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 208(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)

    /* U_L */
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 8(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 8(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 448(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 456(%rsp)

    /* U_R */
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 464(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 472(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 480(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 488(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 496(%rsp)

    /* UL vec idx: 0->216,1->224,2->232,3->448,4->456
       UR vec idx: 0->464,1->472,2->480,3->488,4->496 */

    movq %r12, %rax
    testq %rax, %rax
    jz .Lr_hllc
    movq %r11, %rax
    testq %rax, %rax
    jz .Lr_hllc
    jmp .Lr_hll

.Lr_hllc:
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lr_hllc_neg
    movq $0, %rcx
.Lr_copyFL:
    cmpq $5, %rcx
    jge .Lr_ret
    movsd 240(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 0(%r10,%rcx,8)
    incq %rcx
    jmp .Lr_copyFL

.Lr_hllc_neg:
    movsd 184(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lr_hllc_qneg
    movq $0, %rcx
.Lr_hllcL:
    cmpq $5, %rcx
    jge .Lr_ret
    movsd 320(%rsp,%rcx,8), %xmm0
    cmpq $0, %rcx
    je .Lr_hllcL_s0
    cmpq $1, %rcx
    je .Lr_hllcL_s1
    cmpq $2, %rcx
    je .Lr_hllcL_s2
    cmpq $3, %rcx
    je .Lr_hllcL_s3
    jmp .Lr_hllcL_s4
.Lr_hllcL_s0:
    subsd 216(%rsp), %xmm0
    jmp .Lr_hllcL_g
.Lr_hllcL_s1:
    subsd 224(%rsp), %xmm0
    jmp .Lr_hllcL_g
.Lr_hllcL_s2:
    subsd 232(%rsp), %xmm0
    jmp .Lr_hllcL_g
.Lr_hllcL_s3:
    subsd 448(%rsp), %xmm0
    jmp .Lr_hllcL_g
.Lr_hllcL_s4:
    subsd 456(%rsp), %xmm0
.Lr_hllcL_g:
    mulsd 136(%rsp), %xmm0
    movsd 240(%rsp,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r10,%rcx,8)
    incq %rcx
    jmp .Lr_hllcL

.Lr_hllc_qneg:
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lr_hllc_R
    movq $0, %rcx
.Lr_copyFR:
    cmpq $5, %rcx
    jge .Lr_ret
    movsd 280(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 0(%r10,%rcx,8)
    incq %rcx
    jmp .Lr_copyFR

.Lr_hllc_R:
    movq $0, %rcx
.Lr_hllcR:
    cmpq $5, %rcx
    jge .Lr_ret
    movsd 360(%rsp,%rcx,8), %xmm0
    cmpq $0, %rcx
    je .Lr_hllcR_s0
    cmpq $1, %rcx
    je .Lr_hllcR_s1
    cmpq $2, %rcx
    je .Lr_hllcR_s2
    cmpq $3, %rcx
    je .Lr_hllcR_s3
    jmp .Lr_hllcR_s4
.Lr_hllcR_s0:
    subsd 464(%rsp), %xmm0
    jmp .Lr_hllcR_g
.Lr_hllcR_s1:
    subsd 472(%rsp), %xmm0
    jmp .Lr_hllcR_g
.Lr_hllcR_s2:
    subsd 480(%rsp), %xmm0
    jmp .Lr_hllcR_g
.Lr_hllcR_s3:
    subsd 488(%rsp), %xmm0
    jmp .Lr_hllcR_g
.Lr_hllcR_s4:
    subsd 496(%rsp), %xmm0
.Lr_hllcR_g:
    mulsd 144(%rsp), %xmm0
    movsd 280(%rsp,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r10,%rcx,8)
    incq %rcx
    jmp .Lr_hllcR

.Lr_hll:
    /* if H and hybrid: F = F_L if S_L>0 ; F_R if S_L<=0 and S_R<0 ; else HLL avg */
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lr_hll_FL
    movsd 144(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lr_hll_FR
    movq $0, %rcx
.Lr_hll_mix:
    cmpq $5, %rcx
    jge .Lr_ret
    movsd 144(%rsp), %xmm0
    movsd 240(%rsp,%rcx,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd 136(%rsp), %xmm1
    movsd 280(%rsp,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0

    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    cmpq $0, %rcx
    je .Lr_hll_d0
    cmpq $1, %rcx
    je .Lr_hll_d1
    cmpq $2, %rcx
    je .Lr_hll_d2
    cmpq $3, %rcx
    je .Lr_hll_d3
    jmp .Lr_hll_d4
.Lr_hll_d0:
    movsd 464(%rsp), %xmm2
    subsd 216(%rsp), %xmm2
    jmp .Lr_hll_dg
.Lr_hll_d1:
    movsd 472(%rsp), %xmm2
    subsd 224(%rsp), %xmm2
    jmp .Lr_hll_dg
.Lr_hll_d2:
    movsd 480(%rsp), %xmm2
    subsd 232(%rsp), %xmm2
    jmp .Lr_hll_dg
.Lr_hll_d3:
    movsd 488(%rsp), %xmm2
    subsd 448(%rsp), %xmm2
    jmp .Lr_hll_dg
.Lr_hll_d4:
    movsd 496(%rsp), %xmm2
    subsd 456(%rsp), %xmm2
.Lr_hll_dg:
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    movsd 144(%rsp), %xmm1
    subsd 136(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 0(%r10,%rcx,8)
    incq %rcx
    jmp .Lr_hll_mix

.Lr_hll_FL:
    movq $0, %rcx
.Lr_hll_cFL:
    cmpq $5, %rcx
    jge .Lr_ret
    movsd 240(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 0(%r10,%rcx,8)
    incq %rcx
    jmp .Lr_hll_cFL

.Lr_hll_FR:
    movq $0, %rcx
.Lr_hll_cFR:
    cmpq $5, %rcx
    jge .Lr_ret
    movsd 280(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 0(%r10,%rcx,8)
    incq %rcx
    jmp .Lr_hll_cFR

.Lr_ret:
    add $504, %rsp
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %rbx
    ret

/* visc_add(rdi=cellA idx, rsi=cellB idx, rdx=fluxbuf, xmm0=cvisc); q ptr r15
   Does not touch r15. */
visc_add:
    push %rbx
    push %r9
    push %r10
    push %r12
    push %r13
    sub $96, %rsp

    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
    movsd %xmm0, 0(%rsp)

    movq %rbx, %rax
    call celladdr
    movq %rax, %r9
    movq %r12, %rax
    call celladdr
    movq %rax, %r10

    movsd 8(%r9), %xmm0
    movsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd 0(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)

    movsd 0(%r9), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 8(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)
    movsd 16(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)
    movsd 24(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 40(%rsp)

    movsd 8(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lhalf(%rip), %xmm1
    addsd 48(%r9), %xmm1
    movsd %xmm1, 48(%rsp)

    movsd 0(%r10), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)
    movsd 16(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)
    movsd 24(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 80(%rsp)

    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lhalf(%rip), %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, 88(%rsp)

    movq $0, %rcx
.Lv_loop:
    cmpq $5, %rcx
    jge .Lv_done
    leaq 16(%rsp), %rax
    movsd (%rax,%rcx,8), %xmm0
    leaq 56(%rsp), %rax
    movsd (%rax,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd 8(%rsp), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .Lv_loop
.Lv_done:
    add $96, %rsp
    pop %r13
    pop %r12
    pop %r10
    pop %r9
    pop %rbx
    ret

/* ni_faceflux(rdi=n, rsi=q, rdx=shock, rcx=hybrid,
               xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux) */
ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $400, %rsp

    movq %rdi, %r14          /* n */
    movq %rsi, %r15          /* q  (global, kept throughout) */
    movq %rdx, %r13          /* shock */
    movq %rcx, %r12          /* hybrid */
    movq %r8,  %rbx          /* flux */

    movsd %xmm0, 0(%rsp)      /* tiny */
    movsd %xmm1, 8(%rsp)      /* smalldens */
    movsd %xmm2, 16(%rsp)     /* smallpres */
    movsd %xmm3, 24(%rsp)     /* cvisc */

    movq $0, 32(%rsp)         /* face counter f */

face_loop:
    movq 32(%rsp), %rax
    cmpq %r14, %rax
    jg face_done

    leaq -1(%rax), %rdi        /* A = f-1 */
    leaq 64(%rsp), %rsi
    call reconstruct_plus

    movq 32(%rsp), %rax
    movq %rax, %rdi            /* B = f */
    leaq 128(%rsp), %rsi
    call reconstruct_minus

    movsd 8(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)
    movsd 128(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 128(%rsp)

    movsd 16(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 96(%rsp)
    movsd 160(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 160(%rsp)

    movq 32(%rsp), %rax
    movq %rax, %r9              /* B = f */
    leaq -1(%r9), %r8           /* A = f-1 */

    leaq 1(%r8), %rax
    movq (%r13,%rax,8), %rcx
    leaq 1(%r9), %rax
    movq (%r13,%rax,8), %rdx
    orq %rdx, %rcx
    movq %rcx, 40(%rsp)         /* H */

    leaq 64(%rsp), %rdi
    leaq 128(%rsp), %rsi
    leaq 192(%rsp), %rdx
    movq 40(%rsp), %rcx          /* H */
    movq %r12, %r8               /* hybrid */
    movsd 0(%rsp), %xmm0         /* tiny */
    call riemann

    movq 32(%rsp), %rax
    movq %rax, %r9               /* B = f */
    leaq -1(%r9), %r8            /* A = f-1 */
    movq %r8, %rdi
    movq %r9, %rsi
    leaq 192(%rsp), %rdx
    movsd 24(%rsp), %xmm0         /* cvisc */
    call visc_add

    movq 32(%rsp), %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rcx
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 0(%rcx)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 32(%rcx)

    movq 32(%rsp), %rax
    incq %rax
    movq %rax, 32(%rsp)
    jmp face_loop

face_done:
    add $400, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
