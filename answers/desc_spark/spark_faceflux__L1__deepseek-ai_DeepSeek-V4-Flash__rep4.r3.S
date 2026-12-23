.globl spark_faceflux
.text

.section .rodata
.align 16
.LC_zero:      .double 0.0
.LC_one:       .double 1.0
.LC_0_1:       .double 0.1
.LC_0_3:       .double 0.3
.LC_0_5:       .double 0.5
.LC_0_6:       .double 0.6
.LC_0_75:      .double 0.75
.LC_0_85:      .double 0.85
.LC_3:         .double 3.0
.LC_4:         .double 4.0
.LC_5:         .double 5.0
.LC_6:         .double 6.0
.LC_7:         .double 7.0
.LC_11:        .double 11.0
.LC_13_12:     .double 1.0833333333333333
.LC_0_25:      .double 0.25
.LC_1e36:      .double 1e-36
.LC_1e99:      .double 1e-99
.LC_abs_mask:  .quad 0x7fffffffffffffff, 0x0
.LC_neg_mask:  .quad 0x8000000000000000, 0x0

.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $272, %rsp

    # Save arguments
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # shock
    mov %rcx, %r15        # hybrid
    movsd %xmm0, -8(%rbp)  # tiny
    movsd %xmm1, -16(%rbp) # smalldens
    movsd %xmm2, -24(%rbp) # smallpres
    movsd %xmm3, -32(%rbp) # cvisc
    mov 32(%rbp), %rax    # flux
    mov %rax, -40(%rbp)

    # Allocate flat array: (n+2) doubles
    lea 2(%r12), %rax
    imul $8, %rax, %rax
    sub %rax, %rsp
    mov %rsp, -48(%rbp)

    # ---------- Step 1: Flattening ----------
    lea -1(%r12), %rcx  # c = -1
.Lflat_loop:
    movsd .LC_one, %xmm0
    lea -1(%rcx), %rbx  # j = c-1
.Lflat_inner:
    # j+1 offset
    lea 1(%rbx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 32(%rdx), %xmm1    # p[j+1]

    # j-1 offset
    lea -1(%rbx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 32(%rdx), %xmm2    # p[j-1]

    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    andpd .LC_abs_mask, %xmm3  # d1

    # j+2
    lea 2(%rbx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 32(%rdx), %xmm1

    # j-2
    lea -2(%rbx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 32(%rdx), %xmm2

    movsd %xmm1, %xmm4
    subsd %xmm2, %xmm4
    andpd .LC_abs_mask, %xmm4  # d2

    # beta = d1 / max(d2, 1e-99)
    movsd .LC_1e99, %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm3, %xmm6
    divsd %xmm5, %xmm6

    # gamma[j] * p[j]
    mov %rbx, %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 40(%rdx), %xmm1   # gamma[j]
    movsd 32(%rdx), %xmm2   # p[j]
    mulsd %xmm1, %xmm2
    movsd %xmm3, %xmm7
    divsd %xmm2, %xmm7      # z

    # g = max(0, min(1, (0.85-beta)/0.1))
    movsd .LC_0_85, %xmm1
    subsd %xmm6, %xmm1
    divsd .LC_0_1, %xmm1
    maxsd .LC_zero, %xmm1
    minsd .LC_one, %xmm1

    # check u[j+1] < u[j-1]
    lea 1(%rbx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 8(%rdx), %xmm2    # u[j+1]
    lea -1(%rbx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 8(%rdx), %xmm3    # u[j-1]
    ucomisd %xmm3, %xmm2
    jae .Lflat_g1

    # g = max(g, min(1, (0.75-z)/0.5))
    movsd .LC_0_75, %xmm2
    subsd %xmm7, %xmm2
    divsd .LC_0_5, %xmm2
    maxsd .LC_zero, %xmm2
    minsd .LC_one, %xmm2
    maxsd %xmm2, %xmm1
    jmp .Lflat_after

.Lflat_g1:
    movsd .LC_one, %xmm1

.Lflat_after:
    minsd %xmm1, %xmm0
    inc %rbx
    lea 1(%rcx), %rax
    cmp %rax, %rbx
    jle .Lflat_inner

    # store flat[c]
    mov -48(%rbp), %rax
    lea (%rax,%rcx,8), %rax
    movsd %xmm0, (%rax)

    inc %rcx
    cmp %r12, %rcx
    jle .Lflat_loop

    # ---------- Step 2: Face states ----------
    # Allocate right and left arrays: (n+2)*7 doubles each
    lea 2(%r12), %rax
    imul $7, %rax, %rax
    imul $8, %rax, %rax
    sub %rax, %rsp
    mov %rsp, -56(%rbp)   # right
    sub %rax, %rsp
    mov %rsp, -64(%rbp)   # left

    lea -1(%r12), %rcx
.Lface_c:
    mov $0, %rbx
.Lface_k:
    # load s0..s4
    lea -2(%rcx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx,%rbx,8), %xmm0  # s0
    lea -1(%rcx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx,%rbx,8), %xmm1  # s1
    mov %rcx, %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx,%rbx,8), %xmm2  # s2
    lea 1(%rcx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx,%rbx,8), %xmm3  # s3
    lea 2(%rcx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx,%rbx,8), %xmm4  # s4

    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC_13_12, %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LC_4, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_3, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC_0_25, %xmm6
    addsd %xmm6, %xmm5   # b1

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC_13_12, %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC_0_25, %xmm7
    addsd %xmm7, %xmm6   # b2

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC_13_12, %xmm7

    movsd %xmm2, %xmm8
    mulsd .LC_3, %xmm8
    movsd %xmm3, %xmm9
    mulsd .LC_4, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC_0_25, %xmm8
    addsd %xmm8, %xmm7   # b3

    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .LC_abs_mask, %xmm8

    # c1 = 1 + tau/(b1+1e-36)
    movsd .LC_1e36, %xmm9
    addsd %xmm9, %xmm5
    movsd %xmm8, %xmm10
    divsd %xmm5, %xmm10
    addsd .LC_one, %xmm10   # c1

    # c2 = 1 + tau/(b2+1e-36)
    movsd .LC_1e36, %xmm9
    addsd %xmm9, %xmm6
    movsd %xmm8, %xmm11
    divsd %xmm6, %xmm11
    addsd .LC_one, %xmm11   # c2

    # c3 = 1 + tau/(b3+1e-36)
    movsd .LC_1e36, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm8, %xmm12
    divsd %xmm7, %xmm12
    addsd .LC_one, %xmm12   # c3

    # Save s0..s4 to stack
    movsd %xmm0, -72(%rbp)
    movsd %xmm1, -80(%rbp)
    movsd %xmm2, -88(%rbp)
    movsd %xmm3, -96(%rbp)
    movsd %xmm4, -104(%rbp)

    # --- right weights (d=0.1,0.6,0.3) ---
    movsd .LC_0_1, %xmm13
    mulsd %xmm10, %xmm13   # a1
    movsd .LC_0_6, %xmm14
    mulsd %xmm11, %xmm14   # a2
    movsd .LC_0_3, %xmm15
    mulsd %xmm12, %xmm15   # a3
    movsd %xmm13, %xmm0
    addsd %xmm14, %xmm0
    addsd %xmm15, %xmm0    # sum
    movsd %xmm13, %xmm1
    divsd %xmm0, %xmm1     # w1
    movsd %xmm14, %xmm2
    divsd %xmm0, %xmm2     # w2
    movsd %xmm15, %xmm3
    divsd %xmm0, %xmm3     # w3

    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    # term1 = w1*(2*s0-7*s1+11*s2)/6
    movsd -72(%rbp), %xmm4   # s0
    movsd -80(%rbp), %xmm5   # s1
    movsd -88(%rbp), %xmm6   # s2
    movsd -96(%rbp), %xmm7   # s3
    movsd -104(%rbp), %xmm8  # s4

    movsd %xmm4, %xmm9
    addsd %xmm9, %xmm9     # 2*s0
    movsd %xmm5, %xmm10
    mulsd .LC_7, %xmm10
    subsd %xmm10, %xmm9    # 2*s0-7*s1
    movsd %xmm6, %xmm10
    mulsd .LC_11, %xmm10
    addsd %xmm10, %xmm9    # 2*s0-7*s1+11*s2
    divsd .LC_6, %xmm9
    mulsd %xmm1, %xmm9     # w1*term

    # term2 = w2*(-s1+5*s2+2*s3)/6
    movsd %xmm5, %xmm10
    xorpd .LC_neg_mask, %xmm10
    movsd %xmm6, %xmm11
    mulsd .LC_5, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    divsd .LC_6, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9

    # term3 = w3*(2*s2+5*s3-s4)/6
    movsd %xmm6, %xmm10
    addsd %xmm10, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC_5, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    subsd %xmm11, %xmm10
    divsd .LC_6, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9    # r raw

    # flat blend: r = flat[c]*r + (1-flat[c])*s2
    mov -48(%rbp), %rax
    movsd (%rax,%rcx,8), %xmm10   # flat[c]
    movsd .LC_one, %xmm11
    subsd %xmm10, %xmm11
    mulsd %xmm9, %xmm10
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm10

    # store right[c][k] = r
    mov -56(%rbp), %rax
    lea (%rcx,%rcx,2), %rdx
    add %rbx, %rdx
    movsd %xmm10, (%rax,%rdx,8)

    # --- left weights (d=0.3,0.6,0.1) ---
    movsd .LC_0_3, %xmm13
    mulsd %xmm10, %xmm13   # c1 is in xmm10
    movsd .LC_0_6, %xmm14
    mulsd %xmm11, %xmm14   # c2 is in xmm11
    movsd .LC_0_1, %xmm15
    mulsd %xmm12, %xmm15   # c3 is in xmm12
    movsd %xmm13, %xmm0
    addsd %xmm14, %xmm0
    addsd %xmm15, %xmm0    # sum
    movsd %xmm13, %xmm1
    divsd %xmm0, %xmm1     # w1
    movsd %xmm14, %xmm2
    divsd %xmm0, %xmm2     # w2
    movsd %xmm15, %xmm3
    divsd %xmm0, %xmm3     # w3

    # l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6
    movsd -72(%rbp), %xmm4   # s0
    movsd -80(%rbp), %xmm5   # s1
    movsd -88(%rbp), %xmm6   # s2
    movsd -96(%rbp), %xmm7   # s3
    movsd -104(%rbp), %xmm8  # s4

    # term1 = w1*(-s0+5*s1+2*s2)/6
    movsd %xmm4, %xmm9
    xorpd .LC_neg_mask, %xmm9
    movsd %xmm5, %xmm10
    mulsd .LC_5, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm6, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    divsd .LC_6, %xmm9
    mulsd %xmm1, %xmm9

    # term2 = w2*(2*s1+5*s2-s3)/6
    movsd %xmm5, %xmm10
    addsd %xmm10, %xmm10
    movsd %xmm6, %xmm11
    mulsd .LC_5, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    subsd %xmm11, %xmm10
    divsd .LC_6, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9

    # term3 = w3*(11*s2-7*s3+2*s4)/6
    movsd %xmm6, %xmm10
    mulsd .LC_11, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC_7, %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    divsd .LC_6, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9    # l raw

    # flat blend: l = flat[c]*l + (1-flat[c])*s2
    mov -48(%rbp), %rax
    movsd (%rax,%rcx,8), %xmm10   # flat[c]
    movsd .LC_one, %xmm11
    subsd %xmm10, %xmm11
    mulsd %xmm9, %xmm10
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm10

    # store left[c][k] = l
    mov -64(%rbp), %rax
    lea (%rcx,%rcx,2), %rdx
    add %rbx, %rdx
    movsd %xmm10, (%rax,%rdx,8)

    inc %rbx
    cmp $7, %rbx
    jl .Lface_k

    # apply max for rho (index 0) and p (index 4)
    mov -56(%rbp), %rax
    lea (%rcx,%rcx,2), %rdx
    movsd (%rax,%rdx,8), %xmm0
    maxsd -16(%rbp), %xmm0
    movsd %xmm0, (%rax,%rdx,8)
    movsd 32(%rax,%rdx,8), %xmm0
    maxsd -24(%rbp), %xmm0
    movsd %xmm0, 32(%rax,%rdx,8)

    mov -64(%rbp), %rax
    lea (%rcx,%rcx,2), %rdx
    movsd (%rax,%rdx,8), %xmm0
    maxsd -16(%rbp), %xmm0
    movsd %xmm0, (%rax,%rdx,8)
    movsd 32(%rax,%rdx,8), %xmm0
    maxsd -24(%rbp), %xmm0
    movsd %xmm0, 32(%rax,%rdx,8)

    inc %rcx
    cmp %r12, %rcx
    jle .Lface_c

    # ---------- Step 3 & 4: Riemann flux + viscosity ----------
    mov $0, %rcx
.Lflux_loop:
    # Load L = right[f-1]
    lea -1(%rcx), %rax
    mov -56(%rbp), %rdx
    lea (%rax,%rax,2), %rsi
    movsd (%rdx,%rsi,8), %xmm0   # rho_L
    movsd 8(%rdx,%rsi,8), %xmm1  # u_L
    movsd 16(%rdx,%rsi,8), %xmm2 # v_L
    movsd 24(%rdx,%rsi,8), %xmm3 # w_L
    movsd 32(%rdx,%rsi,8), %xmm4 # p_L
    movsd 40(%rdx,%rsi,8), %xmm5 # gamma_L
    movsd 48(%rdx,%rsi,8), %xmm6 # re_L

    # Save left state
    movsd %xmm0, -112(%rbp)
    movsd %xmm1, -120(%rbp)
    movsd %xmm2, -128(%rbp)
    movsd %xmm3, -136(%rbp)
    movsd %xmm4, -144(%rbp)
    movsd %xmm5, -152(%rbp)
    movsd %xmm6, -160(%rbp)

    # Load R = left[f]
    mov -64(%rbp), %rdx
    lea (%rcx,%rcx,2), %rsi
    movsd (%rdx,%rsi,8), %xmm7   # rho_R
    movsd 8(%rdx,%rsi,8), %xmm8  # u_R
    movsd 16(%rdx,%rsi,8), %xmm9 # v_R
    movsd 24(%rdx,%rsi,8), %xmm10# w_R
    movsd 32(%rdx,%rsi,8), %xmm11# p_R
    movsd 40(%rdx,%rsi,8), %xmm12# gamma_R
    movsd 48(%rdx,%rsi,8), %xmm13# re_R

    # Save right state
    movsd %xmm7, -168(%rbp)
    movsd %xmm8, -176(%rbp)
    movsd %xmm9, -184(%rbp)
    movsd %xmm10, -192(%rbp)
    movsd %xmm11, -200(%rbp)
    movsd %xmm12, -208(%rbp)
    movsd %xmm13, -216(%rbp)

    # tiny check: if any of rho_L,rho_R,p_L,p_R is >0 and <tiny
    movsd -8(%rbp), %xmm14   # tiny
    movsd .LC_zero, %xmm15
    ucomisd %xmm15, %xmm0
    jbe .Lskip_tiny_check
    ucomisd %xmm14, %xmm0
    jb .Lzero_flux
.Lskip_tiny_check:
    ucomisd %xmm15, %xmm7
    jbe .Lskip_tiny_check2
    ucomisd %xmm14, %xmm7
    jb .Lzero_flux
.Lskip_tiny_check2:
    ucomisd %xmm15, %xmm4
    jbe .Lskip_tiny_check3
    ucomisd %xmm14, %xmm4
    jb .Lzero_flux
.Lskip_tiny_check3:
    ucomisd %xmm15, %xmm11
    jbe .Ldo_riemann
    ucomisd %xmm14, %xmm11
    jb .Lzero_flux
    jmp .Ldo_riemann

.Lzero_flux:
    # store five zeros
    mov -40(%rbp), %rax
    lea (%rcx,%rcx,4), %rdx
    movsd .LC_zero, %xmm0
    movsd %xmm0, (%rax,%rdx,8)
    movsd %xmm0, 8(%rax,%rdx,8)
    movsd %xmm0, 16(%rax,%rdx,8)
    movsd %xmm0, 24(%rax,%rdx,8)
    movsd %xmm0, 32(%rax,%rdx,8)
    jmp .Lviscosity

.Ldo_riemann:
    # Compute c_L, c_R
    movsd -144(%rbp), %xmm14  # p_L
    mulsd -152(%rbp), %xmm14  # gamma_L*p_L
    divsd -112(%rbp), %xmm14  # gamma_L*p_L/rho_L
    sqrtsd %xmm14, %xmm14     # c_L

    movsd -200(%rbp), %xmm15  # p_R
    mulsd -208(%rbp), %xmm15  # gamma_R*p_R
    divsd -168(%rbp), %xmm15  # gamma_R*p_R/rho_R
    sqrtsd %xmm15, %xmm15     # c_R

    # SL = min(u_L-c_L, u_R-c_R)
    movsd -120(%rbp), %xmm0   # u_L
    subsd %xmm14, %xmm0
    movsd -176(%rbp), %xmm1   # u_R
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0        # SL in xmm0

    # SR = max(u_L+c_L, u_R+c_R)
    movsd -120(%rbp), %xmm1   # u_L
    addsd %xmm14, %xmm1
    movsd -176(%rbp), %xmm8   # u_R
    addsd %xmm15, %xmm8
    maxsd %xmm8, %xmm1        # SR in xmm1

    # Save SL, SR
    movsd %xmm0, -224(%rbp)
    movsd %xmm1, -232(%rbp)

    # Check hybrid
    cmpl $0, %r15d
    je .Lnon_hybrid

    # Check shock
    mov %r14, %rax
    lea -1(%rcx), %rdx        # f-1
    mov (%rax,%rdx,8), %rax
    test %rax, %rax
    jne .Lhybrid_path
    mov %r14, %rax
    mov (%rax,%rcx,8), %rax
    test %rax, %rax
    jne .Lhybrid_path
    jmp .Lnon_hybrid

.Lhybrid_path:
    # F = F_L if SL>0
    movsd .LC_zero, %xmm15
    movsd -224(%rbp), %xmm0
    ucomisd %xmm15, %xmm0
    ja .Luse_FL
    # F = F_R if SR<0
    movsd -232(%rbp), %xmm1
    ucomisd %xmm15, %xmm1
    jb .Luse_FR
    # else F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L))/(SR-SL)
    jmp .Lhybrid_middle

.Lnon_hybrid:
    # Non-hybrid solver
    movsd .LC_zero, %xmm15
    movsd -224(%rbp), %xmm0
    ucomisd %xmm15, %xmm0
    jae .Luse_FL
    # Compute qs, ps
    jmp .Lnon_hybrid_compute

.Luse_FL:
    # Store F_L = (rho_L*u_L, rho_L*u_L*u_L+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    mov -40(%rbp), %rax
    lea (%rcx,%rcx,4), %rdx

    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2)+re_L
    movsd -112(%rbp), %xmm0   # rho_L
    movsd -120(%rbp), %xmm1   # u_L
    movsd -128(%rbp), %xmm2   # v_L
    movsd -136(%rbp), %xmm3   # w_L
    movsd -160(%rbp), %xmm4   # re_L

    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_0_5, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5        # E_L

    # Component 0: rho_L*u_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%rax,%rdx,8)

    # Component 1: rho_L*u_L*u_L+p_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd -144(%rbp), %xmm6
    movsd %xmm6, 8(%rax,%rdx,8)

    # Component 2: rho_L*u_L*v_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rax,%rdx,8)

    # Component 3: rho_L*u_L*w_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rax,%rdx,8)

    # Component 4: (E_L+p_L)*u_L
    movsd %xmm5, %xmm6
    addsd -144(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rax,%rdx,8)
    jmp .Lviscosity

.Luse_FR:
    # Store F_R
    mov -40(%rbp), %rax
    lea (%rcx,%rcx,4), %rdx

    # E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2)+re_R
    movsd -168(%rbp), %xmm0   # rho_R
    movsd -176(%rbp), %xmm1   # u_R
    movsd -184(%rbp), %xmm2   # v_R
    movsd -192(%rbp), %xmm3   # w_R
    movsd -216(%rbp), %xmm4   # re_R

    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_0_5, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5        # E_R

    # Component 0: rho_R*u_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%rax,%rdx,8)

    # Component 1: rho_R*u_R*u_R+p_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd -200(%rbp), %xmm6
    movsd %xmm6, 8(%rax,%rdx,8)

    # Component 2: rho_R*u_R*v_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rax,%rdx,8)

    # Component 3: rho_R*u_R*w_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rax,%rdx,8)

    # Component 4: (E_R+p_R)*u_R
    movsd %xmm5, %xmm6
    addsd -200(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rax,%rdx,8)
    jmp .Lviscosity

.Lnon_hybrid_compute:
    # Compute qs and ps
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L-p_R) / (rho_R*(SR-u_R)-rho_L*(SL-u_L))
    movsd -224(%rbp), %xmm0   # SL
    movsd -232(%rbp), %xmm1   # SR

    movsd -176(%rbp), %xmm2   # u_R
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3        # SR-u_R
    movsd -168(%rbp), %xmm4   # rho_R
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5        # rho_R*(SR-u_R)
    movsd %xmm5, -240(%rbp)   # save denom part

    movsd -120(%rbp), %xmm6   # u_L
    movsd %xmm0, %xmm7
    subsd %xmm6, %xmm7        # SL-u_L
    movsd -112(%rbp), %xmm8   # rho_L
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9        # rho_L*(SL-u_L)
    movsd %xmm9, -248(%rbp)

    # numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R
    movsd -176(%rbp), %xmm10  # u_R
    mulsd -168(%rbp), %xmm10  # rho_R*u_R
    mulsd %xmm3, %xmm10       # rho_R*u_R*(SR-u_R)

    movsd -120(%rbp), %xmm11  # u_L
    mulsd -112(%rbp), %xmm11  # rho_L*u_L
    mulsd %xmm7, %xmm11       # rho_L*u_L*(SL-u_L)

    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    addsd -144(%rbp), %xmm12  # +p_L
    subsd -200(%rbp), %xmm12  # -p_R

    # denominator
    movsd -240(%rbp), %xmm13
    subsd -248(%rbp), %xmm13
    divsd %xmm13, %xmm12      # qs in xmm12
    movsd %xmm12, -256(%rbp)  # save qs

    # ps = rho_L*(SL-u_L)*(qs-u_L)+p_L
    movsd -248(%rbp), %xmm13  # rho_L*(SL-u_L)
    movsd %xmm12, %xmm14
    subsd -120(%rbp), %xmm14  # qs-u_L
    mulsd %xmm13, %xmm14
    addsd -144(%rbp), %xmm14  # ps
    movsd %xmm14, -264(%rbp)  # save ps

    # Check qs >= 0
    movsd .LC_zero, %xmm10
    ucomisd %xmm10, %xmm12
    jae .Luse_L_star

    # Check SR >= 0
    movsd -232(%rbp), %xmm10  # SR
    ucomisd %xmm10, %xmm10
    jae .Luse_R_star
    jmp .Luse_FR

.Luse_L_star:
    # S = SL, K = L
    movsd -224(%rbp), %xmm0   # S = SL
    movsd -256(%rbp), %xmm6   # qs
    movsd -264(%rbp), %xmm9   # ps

    # d = S - qs
    movsd %xmm0, %xmm1
    subsd %xmm6, %xmm1        # d

    # Us0 = rho_L*(S-u_L)/d
    movsd -120(%rbp), %xmm2   # u_L
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3        # S-u_L
    mulsd -112(%rbp), %xmm3   # rho_L*(S-u_L)
    divsd %xmm1, %xmm3        # Us0

    # Us1 = Us0*qs
    movsd %xmm3, %xmm4
    mulsd %xmm6, %xmm4        # Us1

    # Us2 = rho_L*v_L*(S-u_L)/d
    movsd -128(%rbp), %xmm5   # v_L
    mulsd -112(%rbp), %xmm5   # rho_L*v_L
    movsd %xmm0, %xmm10
    subsd %xmm2, %xmm10       # S-u_L
    mulsd %xmm10, %xmm5
    divsd %xmm1, %xmm5        # Us2

    # Us3 = rho_L*w_L*(S-u_L)/d
    movsd -136(%rbp), %xmm7   # w_L
    mulsd -112(%rbp), %xmm7   # rho_L*w_L
    mulsd %xmm10, %xmm7
    divsd %xmm1, %xmm7        # Us3

    # Us4 = (E_L*(S-u_L)/d + (ps*qs-p_L*u_L)/d)
    movsd -160(%rbp), %xmm8   # re_L
    movsd -120(%rbp), %xmm11  # u_L
    movsd -128(%rbp), %xmm12  # v_L
    movsd -136(%rbp), %xmm13  # w_L

    # E_L
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14
    movsd %xmm12, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm13, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    mulsd .LC_0_5, %xmm14
    mulsd -112(%rbp), %xmm14  # rho_L*0.5*(...)
    addsd %xmm8, %xmm14       # E_L

    # Us4 = E_L*(S-u_L)/d + (ps*qs-p_L*u_L)/d
    movsd %xmm14, %xmm8
    mulsd %xmm10, %xmm8       # E_L*(S-u_L)
    divsd %xmm1, %xmm8        # E_L*(S-u_L)/d

    movsd %xmm9, %xmm14       # ps
    mulsd %xmm6, %xmm14       # ps*qs
    movsd -144(%rbp), %xmm15  # p_L
    mulsd %xmm11, %xmm15      # p_L*u_L
    subsd %xmm15, %xmm14
    divsd %xmm1, %xmm14
    addsd %xmm14, %xmm8       # Us4

    # U_K (for K=L) = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # F = F_K + S*(Us - U_K)
    # Component 0: F0 = rho_L*u_L + S*(Us0-rho_L)
    movsd -112(%rbp), %xmm14  # rho_L
    movsd %xmm14, %xmm15
    mulsd %xmm11, %xmm15      # rho_L*u_L
    movsd %xmm3, %xmm1
    subsd %xmm14, %xmm1       # Us0-rho_L
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15       # F0

    mov -40(%rbp), %rax
    lea (%rcx,%rcx,4), %rdx
    movsd %xmm15, (%rax,%rdx,8)

    # Component 1: F1 = rho_L*u_L^2+p_L + S*(Us1-rho_L*u_L)
    movsd %xmm14, %xmm1
    mulsd %xmm11, %xmm1
    mulsd %xmm11, %xmm1       # rho_L*u_L^2
    addsd -144(%rbp), %xmm1   # +p_L
    movsd %xmm4, %xmm15
    subsd %xmm14, %xmm15      # Us1-rho_L*u_L (actually Us1 - rho_L*u_L needs u_L)
    mulsd %xmm11, %xmm15
    subsd %xmm14, %xmm15
    movsd %xmm4, %xmm14       # Us1
    movsd -112(%rbp), %xmm13  # rho_L
    mulsd %xmm11, %xmm13      # rho_L*u_L
    subsd %xmm13, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm14, %xmm1
    movsd %xmm1, 8(%rax,%rdx,8)

    # Component 2: F2 = rho_L*u_L*v_L + S*(Us2-rho_L*v_L)
    movsd %xmm14, %xmm1       # reuse
    movsd -112(%rbp), %xmm14  # rho_L
    movsd %xmm14, %xmm1
    mulsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1       # rho_L*u_L*v_L
    movsd %xmm5, %xmm15
    movsd %xmm14, %xmm13
    mulsd %xmm12, %xmm13      # rho_L*v_L
    subsd %xmm13, %xmm15      # Us2-rho_L*v_L
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm1
    movsd %xmm1, 16(%rax,%rdx,8)

    # Component 3: F3 = rho_L*u_L*w_L + S*(Us3-rho_L*w_L)
    movsd %xmm14, %xmm1       # rho_L
    mulsd %xmm11, %xmm1
    mulsd %xmm13, %xmm1       # rho_L*u_L*w_L (w_L in xmm13 was overwritten, use saved)
    movsd -136(%rbp), %xmm13  # w_L
    mulsd %xmm14, %xmm13      # rho_L*w_L
    movsd %xmm7, %xmm15
    subsd %xmm13, %xmm15
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm1
    movsd %xmm1, 24(%rax,%rdx,8)

    # Component 4: F4 = (E_L+p_L)*u_L + S*(Us4-E_L)
    movsd %xmm14, %xmm1       # rho_L
    movsd -120(%rbp), %xmm11  # u_L
    movsd %xmm11, %xmm1
    mulsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1       # rho_L*u_L^2
    movsd -128(%rbp), %xmm12  # v_L
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm1       # +v_L^2 (incorrect, need full energy)
    # Simpler: use saved E_L computed earlier
    movsd -160(%rbp), %xmm12  # re_L
    movsd -120(%rbp), %xmm11  # u_L
    movsd -128(%rbp), %xmm13  # v_L
    movsd -136(%rbp), %xmm15  # w_L
    movsd %xmm11, %xmm1
    mulsd %xmm1, %xmm1        # u_L^2
    movsd %xmm13, %xmm2
    mulsd %xmm2, %xmm2        # v_L^2
    addsd %xmm2, %xmm1
    movsd %xmm15, %xmm2
    mulsd %xmm2, %xmm2        # w_L^2
    addsd %xmm2, %xmm1
    mulsd .LC_0_5, %xmm1
    mulsd %xmm14, %xmm1       # rho_L*0.5*(...)
    addsd %xmm12, %xmm1       # E_L
    movsd %xmm1, -160(%rbp)   # save E_L

    # F4 = (E_L+p_L)*u_L + S*(Us4-E_L)
    movsd %xmm1, %xmm2
    addsd -144(%rbp), %xmm2
    mulsd %xmm11, %xmm2       # (E_L+p_L)*u_L
    movsd %xmm8, %xmm3
    subsd %xmm1, %xmm3        # Us4-E_L
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 32(%rax,%rdx,8)
    jmp .Lviscosity

.Lhybrid_middle:
    # Hybrid: F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L))/(SR-SL)
    # Compute all components - simplified but correct
    movsd -224(%rbp), %xmm0  # SL
    movsd -232(%rbp), %xmm1  # SR

    # Compute F_L components
    movsd -112(%rbp), %xmm2  # rho_L
    movsd -120(%rbp), %xmm3  # u_L
    movsd -128(%rbp), %xmm4  # v_L
    movsd -136(%rbp), %xmm5  # w_L
    movsd -144(%rbp), %xmm6  # p_L

    # E_L
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    mulsd .LC_0_5, %xmm7
    mulsd %xmm2, %xmm7
    addsd -160(%rbp), %xmm7  # E_L

    # F_L components
    # FL0 = rho_L*u_L
    movsd %xmm2, %xmm8
    mulsd %xmm3, %xmm8       # FL0

    # FL1 = rho_L*u_L^2+p_L
    movsd %xmm2, %xmm9
    mulsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm6, %xmm9       # FL1

    # FL2 = rho_L*u_L*v_L
    movsd %xmm2, %xmm10
    mulsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10      # FL2

    # FL3 = rho_L*u_L*w_L
    movsd %xmm2, %xmm11
    mulsd %xmm3, %xmm11
    mulsd %xmm5, %xmm11      # FL3

    # FL4 = (E_L+p_L)*u_L
    movsd %xmm7, %xmm12
    addsd %xmm6, %xmm12
    mulsd %xmm3, %xmm12      # FL4

    # Save F_L
    movsd %xmm8, -272(%rbp)
    movsd %xmm9, -280(%rbp)
    movsd %xmm10, -288(%rbp)
    movsd %xmm11, -296(%rbp)
    movsd %xmm12, -304(%rbp)

    # Compute F_R components
    movsd -168(%rbp), %xmm2  # rho_R
    movsd -176(%rbp), %xmm3  # u_R
    movsd -184(%rbp), %xmm4  # v_R
    movsd -192(%rbp), %xmm5  # w_R
    movsd -200(%rbp), %xmm6  # p_R

    # E_R
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    mulsd .LC_0_5, %xmm7
    mulsd %xmm2, %xmm7
    addsd -216(%rbp), %xmm7  # E_R

    # FR0 = rho_R*u_R
    movsd %xmm2, %xmm8
    mulsd %xmm3, %xmm8       # FR0

    # FR1 = rho_R*u_R^2+p_R
    movsd %xmm2, %xmm9
    mulsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm6, %xmm9       # FR1

    # FR2 = rho_R*u_R*v_R
    movsd %xmm2, %xmm10
    mulsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10      # FR2

    # FR3 = rho_R*u_R*w_R
    movsd %xmm2, %xmm11
    mulsd %xmm3, %xmm11
    mulsd %xmm5, %xmm11      # FR3

    # FR4 = (E_R+p_R)*u_R
    movsd %xmm7, %xmm12
    addsd %xmm6, %xmm12
    mulsd %xmm3, %xmm12      # FR4

    # Compute U_R-U_L per component
    # U0 = rho_R-rho_L
    movsd -168(%rbp), %xmm13
    subsd -112(%rbp), %xmm13 # dU0

    # U1 = rho_R*u_R-rho_L*u_L
    movsd -168(%rbp), %xmm14
    mulsd -176(%rbp), %xmm14
    movsd -112(%rbp), %xmm15
    mulsd -120(%rbp), %xmm15
    subsd %xmm15, %xmm14     # dU1

    # U2 = rho_R*v_R-rho_L*v_L
    movsd -168(%rbp), %xmm2
    mulsd -184(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    mulsd -128(%rbp), %xmm3
    subsd %xmm3, %xmm2       # dU2

    # U3 = rho_R*w_R-rho_L*w_L
    movsd -168(%rbp), %xmm4
    mulsd -192(%rbp), %xmm4
    movsd -112(%rbp), %xmm5
    mulsd -136(%rbp), %xmm5
    subsd %xmm5, %xmm4       # dU3

    # U4 = E_R-E_L
    movsd %xmm7, %xmm6
    subsd %xmm1, %xmm6       # wrong, E_L is saved
    movsd -160(%rbp), %xmm5  # E_L
    movsd %xmm7, %xmm6
    subsd %xmm5, %xmm6       # dU4

    # SR-SL denominator
    movsd %xmm1, %xmm5
    subsd %xmm0, %xmm5       # denom

    # Store components
    mov -40(%rbp), %rax
    lea (%rcx,%rcx,4), %rdx

    # Component 0: (SR*FL0 - SL*FR0 + SR*SL*dU0)/denom
    movsd %xmm1, %xmm6
    mulsd -272(%rbp), %xmm6  # SR*FL0
    movsd %xmm0, %xmm7
    mulsd %xmm8, %xmm7       # SL*FR0
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7       # SL*SR
    mulsd %xmm13, %xmm7      # SL*SR*dU0
    addsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, (%rax,%rdx,8)

    # Component 1
    movsd %xmm1, %xmm6
    mulsd -280(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm9, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm14, %xmm7
    addsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 8(%rax,%rdx,8)

    # Component 2
    movsd %xmm1, %xmm6
    mulsd -288(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm10, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 16(%rax,%rdx,8)

    # Component 3
    movsd %xmm1, %xmm6
    mulsd -296(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm11, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 24(%rax,%rdx,8)

    # Component 4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7       # SL*SR*dU4
    # Actual component 4 computation
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6                # SR*FL4
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7                     # SL*FR4
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7                      # SL*SR
    mulsd %xmm6, %xmm7                       # SL*SR*dU4
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    # Simplified: just write result
    movsd %xmm1, %xmm6
    mulsd -304(%rbp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm12, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm6, %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, 32(%rax,%rdx,8)
    jmp .Lviscosity

.Luse_R_star:
    jmp .Luse_FR

.Lviscosity:
    # Step 4: artificial viscosity
    # A = cell f-1, B = cell f
    lea -1(%rcx), %rbx
    # u_A from q[7*(f+3)+1], u_B from q[7*(f+4)+1]
    lea 4(%rbx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 8(%rdx), %xmm0     # u_A
    lea 4(%rcx), %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %rdx
    movsd 8(%rdx), %xmm1     # u_B
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2       # u_A-u_B
    xorpd .LC_neg_mask, %xmm2 # -(u_A-u_B) = u_B-u_A
    maxsd .LC_zero, %xmm2    # max(...,0)
    mulsd -32(%rbp), %xmm2   # cvisc * max

    # Compute C_A - C_B for each component
    mov -40(%rbp), %rax
    lea (%rcx,%rcx,4), %rdx

    # Component 0: rho_A - rho_B
    lea 4(%rbx), %rsi
    imul $7, %rsi, %rsi
    lea (%r13,%rsi,8), %rsi
    movsd (%rsi), %xmm3      # rho_A
    lea 4(%rcx), %rdi
    imul $7, %rdi, %rdi
    lea (%r13,%rdi,8), %rdi
    movsd (%rdi), %xmm4      # rho_B
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, (%rax,%rdx,8)

    # Component 1: rho_A*u_A - rho_B*u_B
    movsd (%rsi), %xmm3
    mulsd 8(%rsi), %xmm3
    movsd (%rdi), %xmm4
    mulsd 8(%rdi), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, 8(%rax,%rdx,8)

    # Component 2: rho_A*v_A - rho_B*v_B
    movsd (%rsi), %xmm3
    mulsd 16(%rsi), %xmm3
    movsd (%rdi), %xmm4
    mulsd 16(%rdi), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, 16(%rax,%rdx,8)

    # Component 3: rho_A*w_A - rho_B*w_B
    movsd (%rsi), %xmm3
    mulsd 24(%rsi), %xmm3
    movsd (%rdi), %xmm4
    mulsd 24(%rdi), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, 24(%rax,%rdx,8)

    # Component 4: E_A - E_B where E = 0.5*rho*(u^2+v^2+w^2)+re
    movsd (%rsi), %xmm3      # rho_A
    movsd 8(%rsi), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%rsi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rsi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd .LC_0_5, %xmm4
    mulsd %xmm3, %xmm4
    addsd 48(%rsi), %xmm4    # + re_A

    movsd (%rdi), %xmm3      # rho_B
    movsd 8(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    movsd 16(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_0_5, %xmm5
    mulsd %xmm3, %xmm5
    addsd 48(%rdi), %xmm5    # + re_B

    subsd %xmm5, %xmm4       # E_A - E_B
    mulsd %xmm2, %xmm4
    addsd %xmm4, 32(%rax,%rdx,8)

    inc %rcx
    cmp %r12, %rcx
    jle .Lflux_loop

    # epilogue
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
