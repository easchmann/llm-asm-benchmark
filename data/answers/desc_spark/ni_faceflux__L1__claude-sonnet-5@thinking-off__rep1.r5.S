/* ni_faceflux implementation in x86-64 AT&T assembly, SSE2 only */

.globl ni_faceflux
.text

.equ CELLSZ, 56   /* 7 doubles * 8 bytes */

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r14        /* n */
    movq %rsi, %r12        /* q */
    movq %rdx, %r13        /* shock */
    movq %rcx, %r15        /* hybrid */
    movq %r8,  %rbx        /* flux (temp) */

    /* Reserve fixed info area: tiny, smalldens, smallpres, cvisc, fluxptr, shockptr */
    sub $48, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movq  %rbx, 32(%rsp)
    movq  %r13, 40(%rsp)

    movq %rsp, %rbp          /* rbp = info base, fixed for rest of function */

    movq %r14, %rbx
    addq $2, %rbx            /* count = n+2 */

    movq %rbx, %rax
    imulq $8, %rax
    movq %rax, %r9            /* flat array size */
    movq %rbx, %rax
    imulq $CELLSZ, %rax
    movq %rax, %r10           /* left/right array size each */

    /* total extra space needed: flat + left + right + 1024 scratch, aligned */
    movq %r9, %rax
    addq %r10, %rax
    addq %r10, %rax
    addq $1024, %rax
    addq $31, %rax
    andq $-16, %rax
    subq %rax, %rsp

    /* dedicated scratch pointer, fixed for rest of function: rsi */
    movq %rsp, %rsi           /* scratch base, 1024 bytes available */

    movq %rsp, %r11
    addq $1024, %r11
    movq %r11, %rbx           /* flat_base */
    movq %rbx, %rax
    addq %r9, %rax
    movq %rax, %r8            /* left_base */
    movq %r8, %rax
    addq %r10, %rax
    movq %rax, %r9            /* right_base */

    /* rbp=info(48 bytes), rsi=scratch(1024 bytes),
       rbx=flat_base, r8=left_base, r9=right_base,
       r12=q, r14=n, r15=hybrid */

    /* ---------------- flatten coefficient loop ---------------- */
    xorq %rdi, %rdi
.flat_loop:
    movq %r14, %rax
    addq $1, %rax
    cmpq %rax, %rdi
    jg .flat_done

    movq %rdi, %rax
    addq $2, %rax
    imulq $CELLSZ, %rax
    addq %r12, %rax        /* &q[cell c], c=rdi-1 */

    movsd 32(%rax), %xmm5
    movsd -CELLSZ+32(%rax), %xmm6
    movsd  CELLSZ+32(%rax), %xmm7
    movsd -2*CELLSZ+32(%rax), %xmm8
    movsd  2*CELLSZ+32(%rax), %xmm9

    movsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    andpd .LPOSMASK(%rip), %xmm0

    movsd %xmm9, %xmm1
    subsd %xmm8, %xmm1
    andpd .LPOSMASK(%rip), %xmm1

    movsd .LD1EM99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3

    movsd 40(%rax), %xmm4
    mulsd %xmm5, %xmm4
    movsd %xmm0, %xmm10
    divsd %xmm4, %xmm10

    movsd .LC085(%rip), %xmm11
    subsd %xmm3, %xmm11
    mulsd .LC10(%rip), %xmm11
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11
    movsd .LONE(%rip), %xmm13
    minsd %xmm13, %xmm11

    movsd 8(%rax), %xmm14
    movsd CELLSZ+8(%rax), %xmm15

    movsd .LONE(%rip), %xmm0

    comisd %xmm14, %xmm15
    jae .flat_no_g
    movsd .LC075(%rip), %xmm1
    subsd %xmm10, %xmm1
    mulsd .LC20(%rip), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .LONE(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm11, %xmm1
    movsd %xmm1, %xmm0
.flat_no_g:
    movsd .LONE(%rip), %xmm1
    minsd %xmm1, %xmm0

    movsd %xmm0, (%rbx,%rdi,8)

    addq $1, %rdi
    jmp .flat_loop
.flat_done:

    /* ---------------- face states loop ---------------- */
    xorq %rdi, %rdi
.face_loop:
    movq %r14, %rax
    addq $1, %rax
    cmpq %rax, %rdi
    jg .face_done

    movq %rdi, %r11
    addq $2, %r11
    imulq $CELLSZ, %r11
    addq %r12, %r11

    movsd (%rbx,%rdi,8), %xmm15

    xorq %rcx, %rcx
.kloop:
    cmpq $7, %rcx
    jge .kloop_done

    movq %rcx, %r10
    imulq $8, %r10

    movsd -2*CELLSZ(%r11,%r10), %xmm0
    movsd -CELLSZ(%r11,%r10), %xmm1
    movsd (%r11,%r10), %xmm2
    movsd CELLSZ(%r11,%r10), %xmm3
    movsd 2*CELLSZ(%r11,%r10), %xmm4

    movsd %xmm0, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6(%rip), %xmm5
    movsd %xmm5, %xmm10

    movsd %xmm1, %xmm5
    xorpd .LSIGNMASK(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6(%rip), %xmm5
    movsd %xmm5, %xmm11

    movsd %xmm2, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .LC1_6(%rip), %xmm5
    movsd %xmm5, %xmm12

    movsd %xmm0, %xmm5
    xorpd .LSIGNMASK(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6(%rip), %xmm5
    movsd %xmm5, %xmm13

    movsd %xmm1, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .LC1_6(%rip), %xmm5
    movsd %xmm5, %xmm14

    movsd %xmm2, %xmm5
    mulsd .LC11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6(%rip), %xmm5
    movsd %xmm5, %xmm9

    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC13_12(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LC4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC3(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 0(%rsi)

    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC13_12(%rip), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 8(%rsi)

    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC13_12(%rip), %xmm5

    movsd %xmm2, %xmm6
    mulsd .LC3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 16(%rsi)

    movsd 0(%rsi), %xmm6
    movsd 16(%rsi), %xmm7
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    andpd .LPOSMASK(%rip), %xmm8

    movsd .LC1EM36(%rip), %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    movsd .LONE(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsi)

    movsd 8(%rsi), %xmm6
    movsd .LC1EM36(%rip), %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    movsd .LONE(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsi)

    movsd 16(%rsi), %xmm6
    movsd .LC1EM36(%rip), %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    movsd .LONE(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsi)

    movsd 24(%rsi), %xmm0
    mulsd .LC01(%rip), %xmm0
    movsd 32(%rsi), %xmm1
    mulsd .LC06(%rip), %xmm1
    movsd 40(%rsi), %xmm2
    mulsd .LC03(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2

    mulsd %xmm10, %xmm0
    mulsd %xmm11, %xmm1
    mulsd %xmm12, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, 48(%rsi)

    movsd 24(%rsi), %xmm0
    mulsd .LC03(%rip), %xmm0
    movsd 32(%rsi), %xmm1
    mulsd .LC06(%rip), %xmm1
    movsd 40(%rsi), %xmm2
    mulsd .LC01(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2

    mulsd %xmm13, %xmm0
    mulsd %xmm14, %xmm1
    mulsd %xmm9,  %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0

    movsd %xmm0, 56(%rsi)
    movsd 48(%rsi), %xmm1
    movsd 56(%rsi), %xmm0

    movsd %xmm15, %xmm2
    movsd .LONE(%rip), %xmm3
    subsd %xmm2, %xmm3

    movsd (%r11,%r10), %xmm5

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm4

    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6

    movsd %xmm6, %xmm0
    movsd %xmm4, %xmm1
    movsd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm5, %xmm8
    subsd %xmm1, %xmm8
    mulsd %xmm8, %xmm7
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    ja .noclip
    movsd %xmm5, %xmm0
    movsd %xmm5, %xmm1
.noclip:
    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r8, %rax
    movsd %xmm1, (%rax,%rcx,8)

    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r9, %rax
    movsd %xmm0, (%rax,%rcx,8)

    addq $1, %rcx
    jmp .kloop
.kloop_done:

    addq $1, %rdi
    jmp .face_loop
.face_done:

    /* ---------------- floor rho, p in left & right ---------------- */
    xorq %rdi, %rdi
.floor_loop:
    movq %r14, %rax
    addq $1, %rax
    cmpq %rax, %rdi
    jg .floor_done

    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r8, %rax
    movq %rdi, %r10
    imulq $CELLSZ, %r10
    addq %r9, %r10

    movsd 8(%rbp), %xmm2
    movsd 16(%rbp), %xmm3

    movsd (%rax), %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm0, 32(%rax)

    movsd (%r10), %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, (%r10)
    movsd 32(%r10), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm0, 32(%r10)

    addq $1, %rdi
    jmp .floor_loop
.floor_done:

    /* ---------------- Riemann flux per face ---------------- */
    xorq %rdi, %rdi
.face_flux_loop:
    cmpq %r14, %rdi
    jg .face_flux_done

    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r9, %rax            /* rax = L = &right[idx=f] */
    movq %rdi, %r10
    addq $1, %r10
    imulq $CELLSZ, %r10
    addq %r8, %r10            /* r10 = R = &left[idx=f+1] */

    movsd 0(%rax), %xmm0
    movsd 0(%r10), %xmm1
    movsd 32(%rax), %xmm2
    movsd 32(%r10), %xmm3

    movsd 0(%rbp), %xmm4

    movsd %xmm0, %xmm5
    minsd %xmm1, %xmm5
    minsd %xmm2, %xmm5
    minsd %xmm3, %xmm5

    movq 32(%rbp), %r11
    movq %rdi, %rcx
    imulq $40, %rcx
    addq %rcx, %r11

    comisd %xmm5, %xmm4
    ja .flux_do_zero
    jmp .flux_real_compute

.flux_do_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.flux_real_compute:
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    movsd 40(%rax), %xmm5
    movsd 48(%rax), %xmm6

    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14

    movsd 40(%r10), %xmm12
    movsd 32(%r10), %xmm11
    movsd 0(%r10), %xmm7
    mulsd %xmm11, %xmm12
    divsd %xmm7, %xmm12
    sqrtsd %xmm12, %xmm15

    movsd 8(%rax), %xmm0
    subsd %xmm14, %xmm0
    movsd 8(%r10), %xmm2
    subsd %xmm15, %xmm2
    minsd %xmm2, %xmm0
    movsd %xmm0, 64(%rsi)

    movsd 8(%rax), %xmm0
    addsd %xmm14, %xmm0
    movsd 8(%r10), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsi)

    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    movsd 48(%rax), %xmm6

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 80(%rsi)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 88(%rsi)
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 96(%rsi)

    movsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    mulsd .LC05(%rip), %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm9, 104(%rsi)
    movsd %xmm0, 112(%rsi)

    movsd 112(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 120(%rsi)

    movsd 80(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, 128(%rsi)

    movsd 88(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 136(%rsi)

    movsd 96(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 144(%rsi)

    movsd 104(%rsi), %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 152(%rsi)

    movsd 0(%r10), %xmm0
    movsd 8(%r10), %xmm1
    movsd 16(%r10), %xmm2
    movsd 24(%r10), %xmm3
    movsd 32(%r10), %xmm4
    movsd 48(%r10), %xmm6

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 160(%rsi)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 168(%rsi)
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 176(%rsi)

    movsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    mulsd .LC05(%rip), %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm9, 184(%rsi)
    movsd %xmm0, 192(%rsi)

    movsd 192(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 200(%rsi)

    movsd 160(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, 208(%rsi)

    movsd 168(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 216(%rsi)

    movsd 176(%rsi), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 224(%rsi)

    movsd 184(%rsi), %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 232(%rsi)

    movq %r15, %rax
    testq %rax, %rax
    jz .not_hybrid_mode

    movq 40(%rbp), %rcx       /* shock ptr */
    movq %rdi, %rax
    imulq $8, %rax
    movq (%rcx,%rax), %rdx
    movq %rdi, %rax
    addq $1, %rax
    imulq $8, %rax
    movq (%rcx,%rax), %r11    /* NOTE: r11 temp use, flux ptr recomputed after */
    orq %r11, %rdx
    jnz .do_hll
    jmp .not_hybrid_mode

.do_hll:
    movq 32(%rbp), %r11
    movq %rdi, %rcx
    imulq $40, %rcx
    addq %rcx, %r11

    movsd 72(%rsi), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hll_FR
    movsd 64(%rsi), %xmm2
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm2
    ja .hll_FL
    jmp .hll_mid
.hll_FL:
    movsd 120(%rsi), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 128(%rsi), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 136(%rsi), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 144(%rsi), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 152(%rsi), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc
.hll_FR:
    movsd 200(%rsi), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 208(%rsi), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 216(%rsi), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 224(%rsi), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 232(%rsi), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc
.hll_mid:
    movsd 72(%rsi), %xmm0
    movsd 64(%rsi), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2

    movsd 120(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd 200(%rsi), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 192(%rsi), %xmm5
    subsd 112(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 0(%r11)

    movsd 128(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd 208(%rsi), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 160(%rsi), %xmm5
    subsd 80(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 8(%r11)

    movsd 136(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd 216(%rsi), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 168(%rsi), %xmm5
    subsd 88(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 16(%r11)

    movsd 144(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd 224(%rsi), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 176(%rsi), %xmm5
    subsd 96(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 24(%r11)

    movsd 152(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd 232(%rsi), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 184(%rsi), %xmm5
    subsd 104(%rsi), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 32(%r11)
    jmp .flux_visc

.not_hybrid_mode:
    movsd 64(%rsi), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .nh_FL
    movsd 72(%rsi), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .nh_FR
    jmp .hllc_real
.nh_FL:
    movsd 120(%rsi), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 128(%rsi), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 136(%rsi), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 144(%rsi), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 152(%rsi), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc
.nh_FR:
    movsd 200(%rsi), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 208(%rsi), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 216(%rsi), %xmm0
    movsd %xmm0, 16(%r11)
    movsd 224(%rsi), %xmm0
    movsd %xmm0, 24(%r11)
    movsd 232(%rsi), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.hllc_real:
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 32(%rax), %xmm2
    movsd 0(%r10), %xmm3
    movsd 8(%r10), %xmm4
    movsd 32(%r10), %xmm5
    movsd 64(%rsi), %xmm6
    movsd 72(%rsi), %xmm7

    movsd %xmm6, %xmm8
    subsd %xmm1, %xmm8
    mulsd %xmm0, %xmm8
    movsd %xmm8, 240(%rsi)     /* lm */

    movsd %xmm7, %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, 248(%rsi)     /* rm */

    movsd %xmm9, %xmm10
    mulsd %xmm4, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm1, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm2, %xmm10
    subsd %xmm5, %xmm10
    movsd %xmm9, %xmm12
    subsd %xmm8, %xmm12
    divsd %xmm12, %xmm10
    movsd %xmm10, 256(%rsi)    /* qs */

    movsd %xmm10, %xmm13
    subsd %xmm1, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm2, %xmm13
    movsd %xmm13, 264(%rsi)    /* ps */

    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm10
    jae .use_L_star
    jmp .use_R_star

.use_L_star:
    movsd %xmm6, %xmm0        /* S = SL */
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    xorpd .LSIGNMASK(%rip), %xmm2
    jmp .star_L

.use_R_star:
    movsd %xmm7, %xmm0        /* S = SR */
    movsd %xmm4, %xmm2
    subsd %xmm0, %xmm2
    xorpd .LSIGNMASK(%rip), %xmm2
    jmp .star_R

.star_L:
    movsd 256(%rsi), %xmm5     /* qs */
    movsd %xmm0, %xmm6          /* S */
    subsd %xmm5, %xmm6           /* dk = S - qs */
    movsd %xmm2, %xmm7           /* nk */
    movsd %xmm7, %xmm8
    divsd %xmm6, %xmm8            /* nk/dk */

    movsd 112(%rsi), %xmm9       /* rho_L */
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, 272(%rsi)      /* Us0 */

    movsd %xmm10, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm11, 280(%rsi)      /* Us1 */

    movsd 88(%rsi), %xmm12        /* U2_L */
    mulsd %xmm8, %xmm12
    movsd %xmm12, 288(%rsi)       /* Us2 */

    movsd 96(%rsi), %xmm13         /* U3_L */
    mulsd %xmm8, %xmm13
    movsd %xmm13, 296(%rsi)        /* Us3 */

    movsd 104(%rsi), %xmm14         /* U4_L */
    mulsd %xmm7, %xmm14
    movsd 264(%rsi), %xmm15            /* ps */
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm14
    movsd 32(%rax), %xmm15             /* p_L */
    movsd 8(%rax), %xmm1                /* u_L */
    mulsd %xmm15, %xmm1
    subsd %xmm1, %xmm14
    divsd %xmm6, %xmm14
    movsd %xmm14, 304(%rsi)             /* Us4 */

    movsd 272(%rsi), %xmm0
    subsd 112(%rsi), %xmm0
    mulsd 64(%rsi), %xmm0
    addsd 120(%rsi), %xmm0
    movsd %xmm0, 0(%r11)

    movsd 280(%rsi), %xmm0
    subsd 80(%rsi), %xmm0
    mulsd 64(%rsi), %xmm0
    addsd 128(%rsi), %xmm0
    movsd %xmm0, 8(%r11)

    movsd 288(%rsi), %xmm0
    subsd 88(%rsi), %xmm0
    mulsd 64(%rsi), %xmm0
    addsd 136(%rsi), %xmm0
    movsd %xmm0, 16(%r11)

    movsd 296(%rsi), %xmm0
    subsd 96(%rsi), %xmm0
    mulsd 64(%rsi), %xmm0
    addsd 144(%rsi), %xmm0
    movsd %xmm0, 24(%r11)

    movsd 304(%rsi), %xmm0
    subsd 104(%rsi), %xmm0
    mulsd 64(%rsi), %xmm0
    addsd 152(%rsi), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.star_R:
    movsd 256(%rsi), %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm7
    movsd %xmm7, %xmm8
    divsd %xmm6, %xmm8

    movsd 192(%rsi), %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, 272(%rsi)

    movsd %xmm10, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm11, 280(%rsi)

    movsd 168(%rsi), %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 288(%rsi)

    movsd 176(%rsi), %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm13, 296(%rsi)

    movsd 184(%rsi), %xmm14
    mulsd %xmm7, %xmm14
    movsd 264(%rsi), %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm14
    movsd 32(%r10), %xmm15
    movsd 8(%r10), %xmm1
    mulsd %xmm15, %xmm1
    subsd %xmm1, %xmm14
    divsd %xmm6, %xmm14
    movsd %xmm14, 304(%rsi)

    movsd 272(%rsi), %xmm0
    subsd 192(%rsi), %xmm0
    mulsd 72(%rsi), %xmm0
    addsd 200(%rsi), %xmm0
    movsd %xmm0, 0(%r11)

    movsd 280(%rsi), %xmm0
    subsd 160(%rsi), %xmm0
    mulsd 72(%rsi), %xmm0
    addsd 208(%rsi), %xmm0
    movsd %xmm0, 8(%r11)

    movsd 288(%rsi), %xmm0
    subsd 168(%rsi), %xmm0
    mulsd 72(%rsi), %xmm0
    addsd 216(%rsi), %xmm0
    movsd %xmm0, 16(%r11)

    movsd 296(%rsi), %xmm0
    subsd 176(%rsi), %xmm0
    mulsd 72(%rsi), %xmm0
    addsd 224(%rsi), %xmm0
    movsd %xmm0, 24(%r11)

    movsd 304(%rsi), %xmm0
    subsd 184(%rsi), %xmm0
    mulsd 72(%rsi), %xmm0
    addsd 232(%rsi), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.flux_visc:
    movq 32(%rbp), %r11
    movq %rdi, %rcx
    imulq $40, %rcx
    addq %rcx, %r11

    movsd 24(%rbp), %xmm0      /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .flux_next

    movq %r12, %rax            /* q */
    movq %rdi, %rcx
    addq $2, %rcx
    imulq $CELLSZ, %rcx
    addq %rax, %rcx            /* &q[cell f-1] */
    movq %rdi, %r10
    addq $3, %r10
    imulq $CELLSZ, %r10
    addq %rax, %r10            /* &q[cell f] */
    movq %rcx, %rax             /* rax = A ptr */

    movsd 8(%rax), %xmm1
    movsd 8(%r10), %xmm2
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3          /* nu */

    movsd 0(%rax), %xmm4
    movsd 16(%rax), %xmm5
    movsd 24(%rax), %xmm6
    movsd 48(%rax), %xmm7

    movsd %xmm4, 320(%rsi)       /* CA0 */
    movsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, 328(%rsi)        /* CA1 */
    movsd %xmm4, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, 336(%rsi)       /* CA2 */
    movsd %xmm4, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, 344(%rsi)       /* CA3 */
    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    mulsd .LC05(%rip), %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm7, %xmm12
    movsd %xmm12, 352(%rsi)       /* CA4 */

    movsd 0(%r10), %xmm4
    movsd 16(%r10), %xmm5
    movsd 24(%r10), %xmm6
    movsd 48(%r10), %xmm7

    movsd %xmm4, 360(%rsi)       /* CB0 */
    movsd %xmm4, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, 368(%rsi)        /* CB1 */
    movsd %xmm4, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, 376(%rsi)       /* CB2 */
    movsd %xmm4, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, 384(%rsi)       /* CB3 */
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    mulsd .LC05(%rip), %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm7, %xmm12
    movsd %xmm12, 392(%rsi)       /* CB4 */

    movsd 320(%rsi), %xmm0
    subsd 360(%rsi), %xmm0
    mulsd %xmm3, %xmm0
    addsd 0(%r11), %xmm0
    movsd %xmm0, 0(%r11)

    movsd 328(%rsi), %xmm0
    subsd 368(%rsi), %xmm0
    mulsd %xmm3, %xmm0
    addsd 8(%r11), %xmm0
    movsd %xmm0, 8(%r11)

    movsd 336(%rsi), %xmm0
    subsd 376(%rsi), %xmm0
    mulsd %xmm3, %xmm0
    addsd 16(%r11), %xmm0
    movsd %xmm0, 16(%r11)

    movsd 344(%rsi), %xmm0
    subsd 384(%rsi), %xmm0
    mulsd %xmm3, %xmm0
    addsd 24(%r11), %xmm0
    movsd %xmm0, 24(%r11)

    movsd 352(%rsi), %xmm0
    subsd 392(%rsi), %xmm0
    mulsd %xmm3, %xmm0
    addsd 32(%r11), %xmm0
    movsd %xmm0, 32(%r11)

.flux_next:
    addq $1, %rdi
    jmp .face_flux_loop
.face_flux_done:

    movq %rbp, %rsp
    addq $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.LPOSMASK:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGNMASK: .quad 0x8000000000000000, 0x8000000000000000
.align 8
.LD1EM99: .double 1e-99
.LC085:   .double 0.85
.LC075:   .double 0.75
.LONE:    .double 1.0
.LC10:    .double 10.0
.LC20:    .double 2.0
.LC2:     .double 2.0
.LC3:     .double 3.0
.LC4:     .double 4.0
.LC5:     .double 5.0
.LC7:     .double 7.0
.LC11:    .double 11.0
.LC1_6:   .double 0.16666666666666666
.LC13_12: .double 1.0833333333333333
.LC025:   .double 0.25
.LC1EM36: .double 1e-36
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LC05:    .double 0.5
