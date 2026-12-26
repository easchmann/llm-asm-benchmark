/* ni_faceflux: WENO reconstruction + flattening + HLL/HLLC Riemann solver + viscosity */
.section .rodata
.balign 16
ABSMASK:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.balign 8
LC1:      .double 1.0
LC2:      .double 2.0
LC3:      .double 3.0
LC4:      .double 4.0
LC5:      .double 5.0
LC6:      .double 6.0
LC7:      .double 7.0
LC11:     .double 11.0
LC025:    .double 0.25
LC_13_12: .double 1.0833333333333333
LC1e36:   .double 1e-36
LC1e99:   .double 1e-99
LC0_1:    .double 0.1
LC0_3:    .double 0.3
LC0_5:    .double 0.5
LC0_6:    .double 0.6
LC0_75:   .double 0.75
LC0_85:   .double 0.85

.text
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $640, %rsp
    mov  %rsp, %rbp

    mov  %rdi, 0(%rbp)
    mov  %rsi, 8(%rbp)
    mov  %rdx, 16(%rbp)
    mov  %rcx, 24(%rbp)
    mov  %r8,  32(%rbp)
    movsd %xmm0, 40(%rbp)
    movsd %xmm1, 48(%rbp)
    movsd %xmm2, 56(%rbp)
    movsd %xmm3, 64(%rbp)

    /* dynamic buffers: Lbuf/Rbuf, each (n+2)*56 bytes */
    mov  0(%rbp), %rax
    add  $2, %rax
    imul $56, %rax, %rax        /* half_size */
    mov  %rax, %r9
    mov  %rax, %rax
    shl  $1, %rax
    add  $15, %rax
    and  $-16, %rax
    sub  %rax, %rsp
    mov  %rsp, %r12              /* Lbuf base */
    lea  (%r12,%r9,1), %r13      /* Rbuf base */

    /* ===================== Phase A: reconstruction ===================== */
    mov  8(%rbp), %r8            /* qbase init = q_ptr */
    mov  %r13, %r9               /* Rptr init */
    mov  %r12, %r10              /* Lptr init */
    mov  0(%rbp), %rbx
    add  $2, %rbx                /* n+2 iterations */

.Lcell_loop:
    /* ---- flattening ---- */
    movsd 32(%r8), %xmm0
    movsd 88(%r8), %xmm1
    movsd 144(%r8), %xmm2
    movsd 200(%r8), %xmm3
    movsd 256(%r8), %xmm4

    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd ABSMASK(%rip), %xmm5

    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd ABSMASK(%rip), %xmm6
    maxsd LC1e99(%rip), %xmm6

    movsd %xmm5, %xmm8
    divsd %xmm6, %xmm8

    movsd 152(%r8), %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm5, %xmm10
    divsd %xmm9, %xmm10

    movsd 120(%r8), %xmm11
    movsd 176(%r8), %xmm12
    comisd %xmm11, %xmm12
    jb .Lflatten_compute
    movsd LC1(%rip), %xmm15
    jmp .Lflatten_done
.Lflatten_compute:
    movsd LC0_85(%rip), %xmm13
    subsd %xmm8, %xmm13
    divsd LC0_1(%rip), %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    minsd LC1(%rip), %xmm13

    movsd LC0_75(%rip), %xmm9
    subsd %xmm10, %xmm9
    divsd LC0_5(%rip), %xmm9
    minsd LC1(%rip), %xmm9

    maxsd %xmm9, %xmm13
    minsd LC1(%rip), %xmm13
    movsd %xmm13, %xmm15
.Lflatten_done:

    xor %r11d, %r11d
.Lk_loop:
    cmp $56, %r11
    jge .Lk_done

    movsd (%r8,%r11,1), %xmm0
    movsd 56(%r8,%r11,1), %xmm1
    movsd 112(%r8,%r11,1), %xmm2
    movsd 168(%r8,%r11,1), %xmm3
    movsd 224(%r8,%r11,1), %xmm4

    /* b1 */
    movsd %xmm1, %xmm5
    mulsd LC2(%rip), %xmm5
    movsd %xmm0, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd LC_13_12(%rip), %xmm6
    movsd %xmm6, %xmm7

    movsd %xmm1, %xmm5
    mulsd LC4(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd LC3(%rip), %xmm6
    movsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    subsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    mulsd LC025(%rip), %xmm8
    addsd %xmm8, %xmm7

    /* b2 */
    movsd %xmm2, %xmm5
    mulsd LC2(%rip), %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd LC_13_12(%rip), %xmm6
    movsd %xmm6, %xmm9

    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd LC025(%rip), %xmm5
    addsd %xmm5, %xmm9

    /* b3 */
    movsd %xmm3, %xmm5
    mulsd LC2(%rip), %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm4, %xmm6
    subsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd LC_13_12(%rip), %xmm6
    movsd %xmm6, %xmm10

    movsd %xmm2, %xmm5
    mulsd LC3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd LC4(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd LC025(%rip), %xmm5
    addsd %xmm5, %xmm10

    /* tau, c1,c2,c3 */
    movsd %xmm7, %xmm11
    subsd %xmm10, %xmm11
    andpd ABSMASK(%rip), %xmm11

    movsd %xmm7, %xmm5
    addsd LC1e36(%rip), %xmm5
    movsd %xmm11, %xmm6
    divsd %xmm5, %xmm6
    addsd LC1(%rip), %xmm6
    movsd %xmm6, %xmm12

    movsd %xmm9, %xmm5
    addsd LC1e36(%rip), %xmm5
    movsd %xmm11, %xmm6
    divsd %xmm5, %xmm6
    addsd LC1(%rip), %xmm6
    movsd %xmm6, %xmm13

    movsd %xmm10, %xmm5
    addsd LC1e36(%rip), %xmm5
    movsd %xmm11, %xmm6
    divsd %xmm5, %xmm6
    addsd LC1(%rip), %xmm6
    movsd %xmm6, %xmm14

    /* right raw */
    movsd %xmm0, %xmm5
    mulsd LC2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd LC7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd LC11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd LC6(%rip), %xmm5
    movsd %xmm5, %xmm7

    movsd %xmm2, %xmm5
    mulsd LC5(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd LC2(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm1, %xmm5
    divsd LC6(%rip), %xmm5
    movsd %xmm5, %xmm8

    movsd %xmm2, %xmm5
    mulsd LC2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd LC5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd LC6(%rip), %xmm5
    movsd %xmm5, %xmm9

    movsd %xmm12, %xmm5
    mulsd LC0_1(%rip), %xmm5
    movsd %xmm13, %xmm6
    mulsd LC0_6(%rip), %xmm6
    movsd %xmm14, %xmm10
    mulsd LC0_3(%rip), %xmm10

    movsd %xmm5, %xmm11
    addsd %xmm6, %xmm11
    addsd %xmm10, %xmm11

    mulsd %xmm7, %xmm5
    mulsd %xmm8, %xmm6
    mulsd %xmm9, %xmm10
    addsd %xmm6, %xmm5
    addsd %xmm10, %xmm5
    divsd %xmm11, %xmm5
    movsd %xmm5, %xmm9

    /* left raw */
    movsd %xmm1, %xmm5
    mulsd LC5(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd LC2(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm0, %xmm5
    divsd LC6(%rip), %xmm5
    movsd %xmm5, %xmm7

    movsd %xmm1, %xmm5
    mulsd LC2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd LC5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    divsd LC6(%rip), %xmm5
    movsd %xmm5, %xmm8

    movsd %xmm2, %xmm5
    mulsd LC11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd LC7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd LC2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd LC6(%rip), %xmm5
    movsd %xmm5, %xmm10

    movsd %xmm12, %xmm5
    mulsd LC0_3(%rip), %xmm5
    movsd %xmm13, %xmm6
    mulsd LC0_6(%rip), %xmm6
    movsd %xmm14, %xmm11
    mulsd LC0_1(%rip), %xmm11

    movsd %xmm5, %xmm0
    addsd %xmm6, %xmm0
    addsd %xmm11, %xmm0

    mulsd %xmm7, %xmm5
    mulsd %xmm8, %xmm6
    mulsd %xmm10, %xmm11
    addsd %xmm6, %xmm5
    addsd %xmm11, %xmm5
    divsd %xmm0, %xmm5

    /* mix with coeff */
    movsd LC1(%rip), %xmm1
    subsd %xmm15, %xmm1

    mulsd %xmm15, %xmm9
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm9

    mulsd %xmm15, %xmm5
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm5

    /* monotonicity */
    movsd %xmm9, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm3
    jbe .Lmono_set
    jmp .Lmono_done
.Lmono_set:
    movsd %xmm2, %xmm9
    movsd %xmm2, %xmm5
.Lmono_done:

    movsd %xmm9, (%r9,%r11,1)
    movsd %xmm5, (%r10,%r11,1)

    add $8, %r11
    jmp .Lk_loop
.Lk_done:

    movsd (%r9), %xmm0
    maxsd 48(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd (%r10), %xmm0
    maxsd 48(%rbp), %xmm0
    movsd %xmm0, (%r10)
    movsd 32(%r9), %xmm0
    maxsd 56(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    movsd 32(%r10), %xmm0
    maxsd 56(%rbp), %xmm0
    movsd %xmm0, 32(%r10)

    add $56, %r8
    add $56, %r9
    add $56, %r10
    dec %rbx
    jnz .Lcell_loop

    /* ===================== Phase B: faces ===================== */
    mov %r13, %r9
    lea 56(%r12,1), %r10
    mov 8(%rbp), %rax
    lea 112(%rax), %r11
    lea 168(%rax), %r12
    mov 16(%rbp), %r13
    lea 8(%r13), %r14
    mov 32(%rbp), %r15
    mov 24(%rbp), %rsi
    mov 0(%rbp), %rbx
    add $1, %rbx

.Lface_loop:
    movsd 0(%r9), %xmm0
    movsd %xmm0, 72(%rbp)
    movsd 8(%r9), %xmm0
    movsd %xmm0, 80(%rbp)
    movsd 16(%r9), %xmm0
    movsd %xmm0, 88(%rbp)
    movsd 24(%r9), %xmm0
    movsd %xmm0, 96(%rbp)
    movsd 32(%r9), %xmm0
    movsd %xmm0, 104(%rbp)
    movsd 40(%r9), %xmm0
    movsd %xmm0, 112(%rbp)
    movsd 48(%r9), %xmm0
    movsd %xmm0, 120(%rbp)

    movsd 0(%r10), %xmm0
    movsd %xmm0, 128(%rbp)
    movsd 8(%r10), %xmm0
    movsd %xmm0, 136(%rbp)
    movsd 16(%r10), %xmm0
    movsd %xmm0, 144(%rbp)
    movsd 24(%r10), %xmm0
    movsd %xmm0, 152(%rbp)
    movsd 32(%r10), %xmm0
    movsd %xmm0, 160(%rbp)
    movsd 40(%r10), %xmm0
    movsd %xmm0, 168(%rbp)
    movsd 48(%r10), %xmm0
    movsd %xmm0, 176(%rbp)

    movsd 72(%rbp), %xmm0
    minsd 128(%rbp), %xmm0
    movsd 104(%rbp), %xmm1
    minsd 160(%rbp), %xmm1
    minsd %xmm1, %xmm0
    comisd 40(%rbp), %xmm0
    jb .Lzero_flux

    movsd 112(%rbp), %xmm0
    mulsd 104(%rbp), %xmm0
    divsd 72(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 184(%rbp)

    movsd 168(%rbp), %xmm0
    mulsd 160(%rbp), %xmm0
    divsd 128(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 192(%rbp)

    movsd 72(%rbp), %xmm0
    movsd %xmm0, 216(%rbp)
    movsd 72(%rbp), %xmm0
    mulsd 80(%rbp), %xmm0
    movsd %xmm0, 224(%rbp)
    movsd 72(%rbp), %xmm0
    mulsd 88(%rbp), %xmm0
    movsd %xmm0, 232(%rbp)
    movsd 72(%rbp), %xmm0
    mulsd 96(%rbp), %xmm0
    movsd %xmm0, 240(%rbp)
    movsd 80(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 88(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 96(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 72(%rbp), %xmm0
    mulsd LC0_5(%rip), %xmm0
    addsd 120(%rbp), %xmm0
    movsd %xmm0, 248(%rbp)

    movsd 128(%rbp), %xmm0
    movsd %xmm0, 256(%rbp)
    movsd 128(%rbp), %xmm0
    mulsd 136(%rbp), %xmm0
    movsd %xmm0, 264(%rbp)
    movsd 128(%rbp), %xmm0
    mulsd 144(%rbp), %xmm0
    movsd %xmm0, 272(%rbp)
    movsd 128(%rbp), %xmm0
    mulsd 152(%rbp), %xmm0
    movsd %xmm0, 280(%rbp)
    movsd 136(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 144(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 152(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 128(%rbp), %xmm0
    mulsd LC0_5(%rip), %xmm0
    addsd 176(%rbp), %xmm0
    movsd %xmm0, 288(%rbp)

    movsd 224(%rbp), %xmm0
    movsd %xmm0, 296(%rbp)
    movsd 224(%rbp), %xmm0
    mulsd 80(%rbp), %xmm0
    addsd 104(%rbp), %xmm0
    movsd %xmm0, 304(%rbp)
    movsd 232(%rbp), %xmm0
    mulsd 80(%rbp), %xmm0
    movsd %xmm0, 312(%rbp)
    movsd 240(%rbp), %xmm0
    mulsd 80(%rbp), %xmm0
    movsd %xmm0, 320(%rbp)
    movsd 248(%rbp), %xmm0
    addsd 104(%rbp), %xmm0
    mulsd 80(%rbp), %xmm0
    movsd %xmm0, 328(%rbp)

    movsd 264(%rbp), %xmm0
    movsd %xmm0, 336(%rbp)
    movsd 264(%rbp), %xmm0
    mulsd 136(%rbp), %xmm0
    addsd 160(%rbp), %xmm0
    movsd %xmm0, 344(%rbp)
    movsd 272(%rbp), %xmm0
    mulsd 136(%rbp), %xmm0
    movsd %xmm0, 352(%rbp)
    movsd 280(%rbp), %xmm0
    mulsd 136(%rbp), %xmm0
    movsd %xmm0, 360(%rbp)
    movsd 288(%rbp), %xmm0
    addsd 160(%rbp), %xmm0
    mulsd 136(%rbp), %xmm0
    movsd %xmm0, 368(%rbp)

    movsd 80(%rbp), %xmm0
    subsd 184(%rbp), %xmm0
    movsd 136(%rbp), %xmm1
    subsd 192(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 200(%rbp)

    movsd 80(%rbp), %xmm0
    addsd 184(%rbp), %xmm0
    movsd 136(%rbp), %xmm1
    addsd 192(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 208(%rbp)

    testq %rsi, %rsi
    jz .Lhllc_entry
    mov (%r13), %rdx
    or  (%r14), %rdx
    testq %rdx, %rdx
    jz .Lhllc_entry

    /* hybrid HLL path */
    movsd 200(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Luse_fluxL
    movsd 208(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Luse_fluxR

    movsd 208(%rbp), %xmm2
    movsd 200(%rbp), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5

    movsd 296(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd 336(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd 216(%rbp), %xmm6
    movsd 256(%rbp), %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 520(%rbp)

    movsd 304(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd 344(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd 224(%rbp), %xmm6
    movsd 264(%rbp), %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 528(%rbp)

    movsd 312(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd 352(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd 232(%rbp), %xmm6
    movsd 272(%rbp), %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 536(%rbp)

    movsd 320(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd 360(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd 240(%rbp), %xmm6
    movsd 280(%rbp), %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 544(%rbp)

    movsd 328(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd 368(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd 248(%rbp), %xmm6
    movsd 288(%rbp), %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 552(%rbp)
    jmp .Lvisc

.Lhllc_entry:
    movsd 200(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Luse_fluxL
    movsd 208(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Luse_fluxR

    movsd 200(%rbp), %xmm0
    subsd 80(%rbp), %xmm0
    mulsd 72(%rbp), %xmm0
    movsd %xmm0, 392(%rbp)

    movsd 208(%rbp), %xmm0
    subsd 136(%rbp), %xmm0
    mulsd 128(%rbp), %xmm0
    movsd %xmm0, 400(%rbp)

    movsd 400(%rbp), %xmm0
    mulsd 136(%rbp), %xmm0
    movsd 392(%rbp), %xmm1
    mulsd 80(%rbp), %xmm1
    subsd %xmm1, %xmm0
    addsd 104(%rbp), %xmm0
    subsd 160(%rbp), %xmm0
    movsd 400(%rbp), %xmm1
    subsd 392(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 376(%rbp)

    movsd 376(%rbp), %xmm0
    subsd 80(%rbp), %xmm0
    mulsd 392(%rbp), %xmm0
    addsd 104(%rbp), %xmm0
    movsd %xmm0, 384(%rbp)

    movsd 376(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lside_L2
    jmp .Lside_R2

.Lside_R2:
    movsd 208(%rbp), %xmm2
    movsd %xmm2, %xmm0
    subsd 136(%rbp), %xmm0
    movsd %xmm0, 464(%rbp)
    movsd %xmm2, %xmm0
    subsd 376(%rbp), %xmm0
    movsd %xmm0, 472(%rbp)
    movsd 128(%rbp), %xmm0
    mulsd 464(%rbp), %xmm0
    divsd 472(%rbp), %xmm0
    movsd %xmm0, 480(%rbp)
    movsd 480(%rbp), %xmm0
    mulsd 376(%rbp), %xmm0
    movsd %xmm0, 488(%rbp)
    movsd 480(%rbp), %xmm0
    mulsd 144(%rbp), %xmm0
    movsd %xmm0, 496(%rbp)
    movsd 480(%rbp), %xmm0
    mulsd 152(%rbp), %xmm0
    movsd %xmm0, 504(%rbp)
    movsd 288(%rbp), %xmm0
    mulsd 464(%rbp), %xmm0
    movsd 384(%rbp), %xmm1
    mulsd 376(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 160(%rbp), %xmm1
    mulsd 136(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd 472(%rbp), %xmm0
    movsd %xmm0, 512(%rbp)

    movsd 480(%rbp), %xmm0
    subsd 256(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 336(%rbp), %xmm0
    movsd %xmm0, 520(%rbp)
    movsd 488(%rbp), %xmm0
    subsd 264(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 344(%rbp), %xmm0
    movsd %xmm0, 528(%rbp)
    movsd 496(%rbp), %xmm0
    subsd 272(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 352(%rbp), %xmm0
    movsd %xmm0, 536(%rbp)
    movsd 504(%rbp), %xmm0
    subsd 280(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 360(%rbp), %xmm0
    movsd %xmm0, 544(%rbp)
    movsd 512(%rbp), %xmm0
    subsd 288(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 368(%rbp), %xmm0
    movsd %xmm0, 552(%rbp)
    jmp .Lvisc

.Lside_L2:
    movsd 200(%rbp), %xmm2
    movsd %xmm2, %xmm0
    subsd 80(%rbp), %xmm0
    movsd %xmm0, 464(%rbp)
    movsd %xmm2, %xmm0
    subsd 376(%rbp), %xmm0
    movsd %xmm0, 472(%rbp)
    movsd 72(%rbp), %xmm0
    mulsd 464(%rbp), %xmm0
    divsd 472(%rbp), %xmm0
    movsd %xmm0, 480(%rbp)
    movsd 480(%rbp), %xmm0
    mulsd 376(%rbp), %xmm0
    movsd %xmm0, 488(%rbp)
    movsd 480(%rbp), %xmm0
    mulsd 88(%rbp), %xmm0
    movsd %xmm0, 496(%rbp)
    movsd 480(%rbp), %xmm0
    mulsd 96(%rbp), %xmm0
    movsd %xmm0, 504(%rbp)
    movsd 248(%rbp), %xmm0
    mulsd 464(%rbp), %xmm0
    movsd 384(%rbp), %xmm1
    mulsd 376(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 104(%rbp), %xmm1
    mulsd 80(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd 472(%rbp), %xmm0
    movsd %xmm0, 512(%rbp)

    movsd 480(%rbp), %xmm0
    subsd 216(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 296(%rbp), %xmm0
    movsd %xmm0, 520(%rbp)
    movsd 488(%rbp), %xmm0
    subsd 224(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 304(%rbp), %xmm0
    movsd %xmm0, 528(%rbp)
    movsd 496(%rbp), %xmm0
    subsd 232(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 312(%rbp), %xmm0
    movsd %xmm0, 536(%rbp)
    movsd 504(%rbp), %xmm0
    subsd 240(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 320(%rbp), %xmm0
    movsd %xmm0, 544(%rbp)
    movsd 512(%rbp), %xmm0
    subsd 248(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 328(%rbp), %xmm0
    movsd %xmm0, 552(%rbp)
    jmp .Lvisc

.Luse_fluxL:
    movsd 296(%rbp), %xmm0
    movsd %xmm0, 520(%rbp)
    movsd 304(%rbp), %xmm0
    movsd %xmm0, 528(%rbp)
    movsd 312(%rbp), %xmm0
    movsd %xmm0, 536(%rbp)
    movsd 320(%rbp), %xmm0
    movsd %xmm0, 544(%rbp)
    movsd 328(%rbp), %xmm0
    movsd %xmm0, 552(%rbp)
    jmp .Lvisc

.Luse_fluxR:
    movsd 336(%rbp), %xmm0
    movsd %xmm0, 520(%rbp)
    movsd 344(%rbp), %xmm0
    movsd %xmm0, 528(%rbp)
    movsd 352(%rbp), %xmm0
    movsd %xmm0, 536(%rbp)
    movsd 360(%rbp), %xmm0
    movsd %xmm0, 544(%rbp)
    movsd 368(%rbp), %xmm0
    movsd %xmm0, 552(%rbp)
    jmp .Lvisc

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 520(%rbp)
    movsd %xmm0, 528(%rbp)
    movsd %xmm0, 536(%rbp)
    movsd %xmm0, 544(%rbp)
    movsd %xmm0, 552(%rbp)

.Lvisc:
    movsd 8(%r11), %xmm0
    movsd 8(%r12), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd 64(%rbp), %xmm0
    movsd %xmm0, %xmm7

    movsd (%r11), %xmm0
    movsd (%r12), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    addsd 520(%rbp), %xmm0
    movsd %xmm0, 0(%r15)

    movsd (%r11), %xmm0
    mulsd 8(%r11), %xmm0
    movsd (%r12), %xmm1
    mulsd 8(%r12), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    addsd 528(%rbp), %xmm0
    movsd %xmm0, 8(%r15)

    movsd (%r11), %xmm0
    mulsd 16(%r11), %xmm0
    movsd (%r12), %xmm1
    mulsd 16(%r12), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    addsd 536(%rbp), %xmm0
    movsd %xmm0, 16(%r15)

    movsd (%r11), %xmm0
    mulsd 24(%r11), %xmm0
    movsd (%r12), %xmm1
    mulsd 24(%r12), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    addsd 544(%rbp), %xmm0
    movsd %xmm0, 24(%r15)

    movsd 8(%r11), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r11), %xmm0
    mulsd LC0_5(%rip), %xmm0
    addsd 48(%r11), %xmm0

    movsd 8(%r12), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd (%r12), %xmm1
    mulsd LC0_5(%rip), %xmm1
    addsd 48(%r12), %xmm1

    subsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    addsd 552(%rbp), %xmm0
    movsd %xmm0, 32(%r15)

    add $56, %r9
    add $56, %r10
    add $56, %r11
    add $56, %r12
    add $8, %r13
    add $8, %r14
    add $40, %r15
    dec %rbx
    jnz .Lface_loop

    mov %rbp, %rsp
    add $640, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size ni_faceflux, .-ni_faceflux
