# spark_faceflux - x86-64 SysV AT&T assembly implementation
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                      double tiny, double smalldens, double smallpres,
#                      double cvisc, double *flux)

.section .rodata
    .align 16
.LABS_MASK:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .align 8
.LD_TINY99:   .double 1.0e-99
.LD_085:      .double 0.85
.LD_075:      .double 0.75
.LD_TEN:      .double 10.0
.LD_TWO:      .double 2.0
.LD_ONE:      .double 1.0
.LD_HALF:     .double 0.5
.LD_1312:     .double 1.0833333333333333
.LD_QUARTER:  .double 0.25
.LD_EPS36:    .double 1.0e-36
.LD_THREE:    .double 3.0
.LD_FOUR:     .double 4.0
.LD_FIVE:     .double 5.0
.LD_SEVEN:    .double 7.0
.LD_ELEVEN:   .double 11.0
.LD_SIXTH:    .double 0.16666666666666666
.LD_P1:       .double 0.1
.LD_P3:       .double 0.3
.LD_P6:       .double 0.6

.text
.globl spark_faceflux
.type spark_faceflux,@function
spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %r8, %r12          # flux
    mov %rsp, %r8           # saved rsp (restore point)
    mov %rsi, %rbx          # q
    mov %rdx, %rbp          # shock
    mov %rdi, %r9           # n
    # rcx already holds hybrid

    # ---- compute dynamic array sizes and allocate stack space ----
    lea 4(%r9), %r10
    shl $3, %r10             # val_size = (n+4)*8
    lea 2(%r9), %r11
    imul $56, %r11, %r11      # qLR_size = (n+2)*56
    mov %r10, %rax
    add %r11, %rax
    add %r11, %rax
    add $256, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    lea 256(%rsp), %r13       # val_base
    lea (%r13,%r10,1), %r14   # qL_base
    lea (%r14,%r11,1), %r15   # qR_base

    # =========================================================
    # Phase 1: flattening coefficients, val[j] for j=-2..n+1
    # =========================================================
    mov %r9, %r10
    add $4, %r10
    lea 112(%rbx), %rdi
    mov %r13, %rsi
.Lph1_loop:
    test %r10, %r10
    jz .Lph1_done
    movsd 88(%rdi), %xmm4      # p(j+1)
    movsd -24(%rdi), %xmm5     # p(j-1)
    movsd %xmm4, %xmm6
    subsd %xmm5, %xmm6
    andpd .LABS_MASK(%rip), %xmm6      # d

    movsd 144(%rdi), %xmm7     # p(j+2)
    movsd -80(%rdi), %xmm8      # p(j-2)
    movsd %xmm7, %xmm9
    subsd %xmm8, %xmm9
    andpd .LABS_MASK(%rip), %xmm9
    movsd .LD_TINY99(%rip), %xmm10
    maxsd %xmm10, %xmm9          # denom

    movsd %xmm6, %xmm10
    divsd %xmm9, %xmm10            # beta

    movsd 40(%rdi), %xmm11      # gamma(j)
    movsd 32(%rdi), %xmm12        # p(j)
    mulsd %xmm12, %xmm11
    movsd %xmm6, %xmm13
    divsd %xmm11, %xmm13             # z

    movsd 64(%rdi), %xmm14       # u(j+1)
    movsd -48(%rdi), %xmm15        # u(j-1)
    comisd %xmm15, %xmm14
    jae .Lph1_else

    movsd .LD_085(%rip), %xmm4
    subsd %xmm10, %xmm4
    mulsd .LD_TEN(%rip), %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    movsd .LD_ONE(%rip), %xmm5
    minsd %xmm5, %xmm4              # A

    movsd .LD_075(%rip), %xmm6
    subsd %xmm13, %xmm6
    mulsd .LD_TWO(%rip), %xmm6
    movsd .LD_ONE(%rip), %xmm7
    minsd %xmm7, %xmm6               # B

    maxsd %xmm6, %xmm4
    jmp .Lph1_store
.Lph1_else:
    movsd .LD_ONE(%rip), %xmm4
.Lph1_store:
    movsd %xmm4, (%rsi)
    add $56, %rdi
    add $8, %rsi
    dec %r10
    jmp .Lph1_loop
.Lph1_done:

    # =========================================================
    # Phase 2: reconstruction, c = -1..n
    # =========================================================
    mov %r9, %r10
    add $2, %r10
    lea 168(%rbx), %rdi
    mov %r13, %rax
    mov %r14, %rdx
    mov %r15, %rsi
.Lph2_loop:
    test %r10, %r10
    jz .Lph2_done

    movsd (%rax), %xmm4
    movsd 8(%rax), %xmm5
    minsd %xmm5, %xmm4
    movsd 16(%rax), %xmm5
    minsd %xmm5, %xmm4
    movsd %xmm4, -256(%r13)       # flat

    xor %r11, %r11
.Lph2_var:
    movsd -112(%rdi,%r11,8), %xmm4   # s0
    movsd -56(%rdi,%r11,8), %xmm5     # s1
    movsd (%rdi,%r11,8), %xmm6         # s2
    movsd 56(%rdi,%r11,8), %xmm7        # s3
    movsd 112(%rdi,%r11,8), %xmm8        # s4

    # b1
    movsd %xmm4, %xmm9
    movsd %xmm5, %xmm12
    mulsd .LD_TWO(%rip), %xmm12
    subsd %xmm12, %xmm9
    addsd %xmm6, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .LD_1312(%rip), %xmm9
    movsd %xmm4, %xmm12
    movsd %xmm5, %xmm13
    mulsd .LD_FOUR(%rip), %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    mulsd .LD_THREE(%rip), %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .LD_QUARTER(%rip), %xmm12
    addsd %xmm12, %xmm9

    # b2
    movsd %xmm5, %xmm10
    movsd %xmm6, %xmm12
    mulsd .LD_TWO(%rip), %xmm12
    subsd %xmm12, %xmm10
    addsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LD_1312(%rip), %xmm10
    movsd %xmm5, %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .LD_QUARTER(%rip), %xmm12
    addsd %xmm12, %xmm10

    # b3
    movsd %xmm6, %xmm11
    movsd %xmm7, %xmm12
    mulsd .LD_TWO(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .LD_1312(%rip), %xmm11
    movsd %xmm6, %xmm12
    mulsd .LD_THREE(%rip), %xmm12
    movsd %xmm7, %xmm13
    mulsd .LD_FOUR(%rip), %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm8, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .LD_QUARTER(%rip), %xmm12
    addsd %xmm12, %xmm11

    # tau
    movsd %xmm9, %xmm12
    subsd %xmm11, %xmm12
    andpd .LABS_MASK(%rip), %xmm12

    # c1,c2,c3
    movsd %xmm9, %xmm13
    addsd .LD_EPS36(%rip), %xmm13
    movsd %xmm12, %xmm14
    divsd %xmm13, %xmm14
    movsd .LD_ONE(%rip), %xmm9
    addsd %xmm14, %xmm9

    movsd %xmm10, %xmm13
    addsd .LD_EPS36(%rip), %xmm13
    movsd %xmm12, %xmm14
    divsd %xmm13, %xmm14
    movsd .LD_ONE(%rip), %xmm10
    addsd %xmm14, %xmm10

    movsd %xmm11, %xmm13
    addsd .LD_EPS36(%rip), %xmm13
    movsd %xmm12, %xmm14
    divsd %xmm13, %xmm14
    movsd .LD_ONE(%rip), %xmm11
    addsd %xmm14, %xmm11

    # right: rf0,rf1,rf2
    movsd %xmm4, %xmm12
    mulsd .LD_TWO(%rip), %xmm12
    movsd %xmm5, %xmm13
    mulsd .LD_SEVEN(%rip), %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    mulsd .LD_ELEVEN(%rip), %xmm13
    addsd %xmm13, %xmm12
    mulsd .LD_SIXTH(%rip), %xmm12

    movsd %xmm9, %xmm13
    mulsd .LD_P1(%rip), %xmm13
    movsd %xmm13, %xmm15
    mulsd %xmm12, %xmm13
    movsd %xmm13, %xmm14

    movsd %xmm6, %xmm12
    mulsd .LD_FIVE(%rip), %xmm12
    movsd %xmm7, %xmm13
    mulsd .LD_TWO(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm5, %xmm12
    mulsd .LD_SIXTH(%rip), %xmm12

    movsd %xmm10, %xmm13
    mulsd .LD_P6(%rip), %xmm13
    addsd %xmm13, %xmm15
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm14

    movsd %xmm6, %xmm12
    mulsd .LD_TWO(%rip), %xmm12
    movsd %xmm7, %xmm13
    mulsd .LD_FIVE(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm8, %xmm12
    mulsd .LD_SIXTH(%rip), %xmm12

    movsd %xmm11, %xmm13
    mulsd .LD_P3(%rip), %xmm13
    addsd %xmm13, %xmm15
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm14

    divsd %xmm15, %xmm14
    movsd %xmm14, -248(%r13)      # right_pre

    # left: lf0,lf1,lf2
    movsd %xmm5, %xmm12
    mulsd .LD_FIVE(%rip), %xmm12
    movsd %xmm6, %xmm13
    mulsd .LD_TWO(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm4, %xmm12
    mulsd .LD_SIXTH(%rip), %xmm12

    movsd %xmm9, %xmm13
    mulsd .LD_P3(%rip), %xmm13
    movsd %xmm13, %xmm15
    mulsd %xmm12, %xmm13
    movsd %xmm13, %xmm14

    movsd %xmm5, %xmm12
    mulsd .LD_TWO(%rip), %xmm12
    movsd %xmm6, %xmm13
    mulsd .LD_FIVE(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm7, %xmm12
    mulsd .LD_SIXTH(%rip), %xmm12

    movsd %xmm10, %xmm13
    mulsd .LD_P6(%rip), %xmm13
    addsd %xmm13, %xmm15
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm14

    movsd %xmm6, %xmm12
    mulsd .LD_ELEVEN(%rip), %xmm12
    movsd %xmm7, %xmm13
    mulsd .LD_SEVEN(%rip), %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm8, %xmm13
    mulsd .LD_TWO(%rip), %xmm13
    addsd %xmm13, %xmm12
    mulsd .LD_SIXTH(%rip), %xmm12

    movsd %xmm11, %xmm13
    mulsd .LD_P1(%rip), %xmm13
    addsd %xmm13, %xmm15
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm14

    divsd %xmm15, %xmm14           # left_pre

    # mix with flat
    movsd -256(%r13), %xmm12
    movsd -248(%r13), %xmm13
    subsd %xmm6, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm6, %xmm15
    addsd %xmm13, %xmm15           # right_mixed

    movsd %xmm14, %xmm13
    subsd %xmm6, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm6, %xmm14
    addsd %xmm13, %xmm14           # left_mixed

    # monotonicity (branchless)
    movsd %xmm15, %xmm4
    subsd %xmm6, %xmm4
    movsd %xmm6, %xmm5
    subsd %xmm14, %xmm5
    mulsd %xmm5, %xmm4
    pxor %xmm7, %xmm7
    cmpsd $2, %xmm7, %xmm4          # mask = (diff<=0)

    movsd %xmm4, %xmm5
    andpd %xmm6, %xmm5
    movsd %xmm4, %xmm8
    andnpd %xmm15, %xmm8
    orpd %xmm8, %xmm5
    movsd %xmm5, %xmm15

    movsd %xmm4, %xmm5
    andpd %xmm6, %xmm5
    movsd %xmm4, %xmm8
    andnpd %xmm14, %xmm8
    orpd %xmm8, %xmm5
    movsd %xmm5, %xmm14

    cmp $0, %r11
    jne .Lph2_notdens
    maxsd %xmm1, %xmm15
    maxsd %xmm1, %xmm14
    jmp .Lph2_clamped
.Lph2_notdens:
    cmp $4, %r11
    jne .Lph2_clamped
    maxsd %xmm2, %xmm15
    maxsd %xmm2, %xmm14
.Lph2_clamped:
    movsd %xmm15, (%rsi,%r11,8)
    movsd %xmm14, (%rdx,%r11,8)

    inc %r11
    cmp $7, %r11
    jl .Lph2_var

    add $56, %rdi
    add $8, %rax
    add $56, %rdx
    add $56, %rsi
    dec %r10
    jmp .Lph2_loop
.Lph2_done:

    # =========================================================
    # Phase 3: Riemann solver + viscosity, faces f=0..n
    # =========================================================
    add $56, %r14            # qL_base -> pR init
    add $168, %rbx            # q -> pQ init (cell -1+4=3)
    mov %r9, %r11
    add $1, %r11

.Lph3_loop:
    test %r11, %r11
    jz .Lph3_done

    movsd (%r15), %xmm4
    movsd (%r14), %xmm5
    movsd 32(%r15), %xmm6
    movsd 32(%r14), %xmm7

    xorpd %xmm8, %xmm8
    xor %r10d, %r10d

    comisd %xmm8, %xmm4
    jbe .Lph3_s1
    comisd %xmm0, %xmm4
    jae .Lph3_s1
    mov $1, %r10d
.Lph3_s1:
    comisd %xmm8, %xmm5
    jbe .Lph3_s2
    comisd %xmm0, %xmm5
    jae .Lph3_s2
    mov $1, %r10d
.Lph3_s2:
    comisd %xmm8, %xmm6
    jbe .Lph3_s3
    comisd %xmm0, %xmm6
    jae .Lph3_s3
    mov $1, %r10d
.Lph3_s3:
    comisd %xmm8, %xmm7
    jbe .Lph3_s4
    comisd %xmm0, %xmm7
    jae .Lph3_s4
    mov $1, %r10d
.Lph3_s4:
    test %r10d, %r10d
    jnz .Lph3_zero

    # ---- left side ----
    movsd (%r15), %xmm4
    movsd 8(%r15), %xmm5
    movsd 16(%r15), %xmm6
    movsd 24(%r15), %xmm7
    movsd 32(%r15), %xmm8
    movsd 40(%r15), %xmm9
    movsd 48(%r15), %xmm10

    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11
    divsd %xmm4, %xmm11
    sqrtsd %xmm11, %xmm11
    movsd %xmm11, -176(%r13)

    movsd %xmm5, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm7, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm4, %xmm12
    mulsd .LD_HALF(%rip), %xmm12
    addsd %xmm10, %xmm12

    movsd %xmm4, -256(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -248(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm13, -240(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm13, -232(%r13)
    movsd %xmm12, -224(%r13)

    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -216(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm8, %xmm13
    movsd %xmm13, -208(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm13, -200(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm13, -192(%r13)
    movsd %xmm12, %xmm13
    addsd %xmm8, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -184(%r13)

    movsd %xmm5, -168(%r13)
    movsd %xmm8, -160(%r13)

    # ---- right side ----
    movsd (%r14), %xmm4
    movsd 8(%r14), %xmm5
    movsd 16(%r14), %xmm6
    movsd 24(%r14), %xmm7
    movsd 32(%r14), %xmm8
    movsd 40(%r14), %xmm9
    movsd 48(%r14), %xmm10

    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11
    divsd %xmm4, %xmm11
    sqrtsd %xmm11, %xmm11
    movsd %xmm11, -64(%r13)

    movsd %xmm5, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm7, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm4, %xmm12
    mulsd .LD_HALF(%rip), %xmm12
    addsd %xmm10, %xmm12

    movsd %xmm4, -144(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -136(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm13, -128(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm13, -120(%r13)
    movsd %xmm12, -112(%r13)

    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -104(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm8, %xmm13
    movsd %xmm13, -96(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm13, -88(%r13)
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm13, -80(%r13)
    movsd %xmm12, %xmm13
    addsd %xmm8, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -72(%r13)

    movsd %xmm5, -56(%r13)
    movsd %xmm8, -48(%r13)

    # SL, SR
    movsd -168(%r13), %xmm4
    subsd -176(%r13), %xmm4
    movsd -56(%r13), %xmm5
    subsd -64(%r13), %xmm5
    minsd %xmm5, %xmm4
    movsd %xmm4, -152(%r13)

    movsd -168(%r13), %xmm4
    addsd -176(%r13), %xmm4
    movsd -56(%r13), %xmm5
    addsd -64(%r13), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, -40(%r13)

    test %rcx, %rcx
    jz .Lph3_normal
    mov (%rbp), %rax
    or 8(%rbp), %rax
    test %rax, %rax
    jz .Lph3_normal

    # ---- HLL branch ----
    movsd -152(%r13), %xmm4
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    ja .Lph3_hll_left
    movsd -40(%r13), %xmm4
    comisd %xmm5, %xmm4
    jb .Lph3_hll_right

    movsd -40(%r13), %xmm6
    movsd -152(%r13), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm6, %xmm9
    subsd %xmm7, %xmm9
    mov $0, %r10
.Lph3_hllcombo:
    movsd -216(%r13,%r10,8), %xmm10
    mulsd %xmm6, %xmm10
    movsd -104(%r13,%r10,8), %xmm11
    mulsd %xmm7, %xmm11
    subsd %xmm11, %xmm10
    movsd -144(%r13,%r10,8), %xmm11
    subsd -256(%r13,%r10,8), %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm10
    divsd %xmm9, %xmm10
    movsd %xmm10, (%r12,%r10,8)
    inc %r10
    cmp $5, %r10
    jl .Lph3_hllcombo
    jmp .Lph3_visc

.Lph3_hll_left:
    mov $0, %r10
.Lph3_hllcopyL:
    movsd -216(%r13,%r10,8), %xmm10
    movsd %xmm10, (%r12,%r10,8)
    inc %r10
    cmp $5, %r10
    jl .Lph3_hllcopyL
    jmp .Lph3_visc

.Lph3_hll_right:
    mov $0, %r10
.Lph3_hllcopyR:
    movsd -104(%r13,%r10,8), %xmm10
    movsd %xmm10, (%r12,%r10,8)
    inc %r10
    cmp $5, %r10
    jl .Lph3_hllcopyR
    jmp .Lph3_visc

.Lph3_normal:
    movsd -152(%r13), %xmm4
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    jb .Lph3_notleft
    mov $0, %r10
.Lph3_copyL2:
    movsd -216(%r13,%r10,8), %xmm10
    movsd %xmm10, (%r12,%r10,8)
    inc %r10
    cmp $5, %r10
    jl .Lph3_copyL2
    jmp .Lph3_visc

.Lph3_notleft:
    movsd -40(%r13), %xmm4
    subsd -56(%r13), %xmm4
    movsd -144(%r13), %xmm5
    movsd %xmm5, %xmm6
    mulsd -56(%r13), %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7

    movsd -152(%r13), %xmm8
    subsd -168(%r13), %xmm8
    movsd -256(%r13), %xmm9
    movsd %xmm9, %xmm10
    mulsd -168(%r13), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11

    movsd %xmm6, %xmm12
    subsd %xmm10, %xmm12
    addsd -160(%r13), %xmm12
    subsd -48(%r13), %xmm12

    movsd %xmm7, %xmm13
    subsd %xmm11, %xmm13

    divsd %xmm13, %xmm12
    movsd %xmm12, -32(%r13)       # qs

    movsd -256(%r13), %xmm4
    movsd -152(%r13), %xmm5
    subsd -168(%r13), %xmm5
    mulsd %xmm5, %xmm4
    movsd -32(%r13), %xmm6
    subsd -168(%r13), %xmm6
    mulsd %xmm6, %xmm4
    addsd -160(%r13), %xmm4
    movsd %xmm4, -24(%r13)         # ps

    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm12
    jb .Lph3_qsneg
    jmp .Lph3_leftstar
.Lph3_qsneg:
    movsd -40(%r13), %xmm4
    comisd %xmm14, %xmm4
    jae .Lph3_rightstar
    mov $0, %r10
.Lph3_copyR2:
    movsd -104(%r13,%r10,8), %xmm10
    movsd %xmm10, (%r12,%r10,8)
    inc %r10
    cmp $5, %r10
    jl .Lph3_copyR2
    jmp .Lph3_visc

.Lph3_leftstar:
    movsd -152(%r13), %xmm7
    movsd %xmm7, %xmm8
    subsd -168(%r13), %xmm8
    movsd %xmm7, %xmm9
    subsd -32(%r13), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10

    movsd -24(%r13), %xmm11
    mulsd -32(%r13), %xmm11
    movsd -160(%r13), %xmm12
    mulsd -168(%r13), %xmm12
    subsd %xmm12, %xmm11
    divsd %xmm9, %xmm11
    movsd %xmm11, -16(%r13)

    movsd -256(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, %xmm13
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -216(%r13), %xmm12
    movsd %xmm12, (%r12)

    movsd -248(%r13), %xmm4
    movsd %xmm13, %xmm12
    mulsd -32(%r13), %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -208(%r13), %xmm12
    movsd %xmm12, 8(%r12)

    movsd -240(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -200(%r13), %xmm12
    movsd %xmm12, 16(%r12)

    movsd -232(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -192(%r13), %xmm12
    movsd %xmm12, 24(%r12)

    movsd -224(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    addsd -16(%r13), %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -184(%r13), %xmm12
    movsd %xmm12, 32(%r12)
    jmp .Lph3_visc

.Lph3_rightstar:
    movsd -40(%r13), %xmm7
    movsd %xmm7, %xmm8
    subsd -56(%r13), %xmm8
    movsd %xmm7, %xmm9
    subsd -32(%r13), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10

    movsd -24(%r13), %xmm11
    mulsd -32(%r13), %xmm11
    movsd -48(%r13), %xmm12
    mulsd -56(%r13), %xmm12
    subsd %xmm12, %xmm11
    divsd %xmm9, %xmm11
    movsd %xmm11, -16(%r13)

    movsd -144(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, %xmm13
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -104(%r13), %xmm12
    movsd %xmm12, (%r12)

    movsd -136(%r13), %xmm4
    movsd %xmm13, %xmm12
    mulsd -32(%r13), %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -96(%r13), %xmm12
    movsd %xmm12, 8(%r12)

    movsd -128(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -88(%r13), %xmm12
    movsd %xmm12, 16(%r12)

    movsd -120(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -80(%r13), %xmm12
    movsd %xmm12, 24(%r12)

    movsd -112(%r13), %xmm4
    movsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    addsd -16(%r13), %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm7, %xmm12
    addsd -72(%r13), %xmm12
    movsd %xmm12, 32(%r12)
    jmp .Lph3_visc

.Lph3_zero:
    pxor %xmm9, %xmm9
    movsd %xmm9, (%r12)
    movsd %xmm9, 8(%r12)
    movsd %xmm9, 16(%r12)
    movsd %xmm9, 24(%r12)
    movsd %xmm9, 32(%r12)

.Lph3_visc:
    movsd 8(%rbx), %xmm4         # uA
    movsd 64(%rbx), %xmm5          # uB
    movsd %xmm4, %xmm6
    subsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6
    mulsd %xmm3, %xmm6               # nu

    movsd (%rbx), %xmm8             # rhoA
    movsd 56(%rbx), %xmm9             # rhoB

    movsd %xmm8, %xmm10
    subsd %xmm9, %xmm10
    mulsd %xmm6, %xmm10
    addsd (%r12), %xmm10
    movsd %xmm10, (%r12)

    movsd %xmm8, %xmm10
    mulsd %xmm4, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm5, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    addsd 8(%r12), %xmm10
    movsd %xmm10, 8(%r12)

    movsd 16(%rbx), %xmm12            # vA
    movsd 72(%rbx), %xmm13              # vB

    movsd %xmm8, %xmm10
    mulsd %xmm12, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm13, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    addsd 16(%r12), %xmm10
    movsd %xmm10, 16(%r12)

    movsd 24(%rbx), %xmm14             # wA
    movsd 80(%rbx), %xmm15               # wB

    movsd %xmm8, %xmm10
    mulsd %xmm14, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    addsd 24(%r12), %xmm10
    movsd %xmm10, 24(%r12)

    movsd %xmm4, %xmm10
    mulsd %xmm4, %xmm10
    movsd %xmm12, %xmm11
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm14, %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm8, %xmm10
    mulsd .LD_HALF(%rip), %xmm10
    addsd 48(%rbx), %xmm10               # consA4

    movsd %xmm5, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm13, %xmm12
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm15, %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm12, %xmm11
    mulsd %xmm9, %xmm11
    mulsd .LD_HALF(%rip), %xmm11
    addsd 104(%rbx), %xmm11               # consB4

    subsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    addsd 32(%r12), %xmm10
    movsd %xmm10, 32(%r12)

    add $56, %r15
    add $56, %r14
    add $56, %rbx
    add $8, %rbp
    add $40, %r12
    dec %r11
    jmp .Lph3_loop
.Lph3_done:

    mov %r8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size spark_faceflux, .-spark_faceflux
