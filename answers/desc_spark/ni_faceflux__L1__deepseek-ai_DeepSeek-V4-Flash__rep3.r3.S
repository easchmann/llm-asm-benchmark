.text
.globl ni_faceflux

ni_faceflux:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $200, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # shock
    movq    %rcx, -32(%rbp)     # hybrid
    movsd   %xmm0, -40(%rbp)    # tiny
    movsd   %xmm1, -48(%rbp)    # smalldens
    movsd   %xmm2, -56(%rbp)    # smallpres
    movsd   %xmm3, -64(%rbp)    # cvisc
    movq    %r8, -72(%rbp)      # flux

    # Allocate flat[n+2]
    movq    -8(%rbp), %rax
    addq    $2, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, -80(%rbp)     # flat base

    # Allocate left[n+2][7] and right[n+2][7] in one block
    movq    -8(%rbp), %rax
    addq    $2, %rax
    imulq   $7, %rax
    shlq    $4, %rax            # * 16 (two arrays)
    subq    %rax, %rsp
    movq    %rsp, -88(%rbp)     # left base
    movq    -8(%rbp), %rax
    addq    $2, %rax
    imulq   $7, %rax
    shlq    $3, %rax            # size of one array
    movq    -88(%rbp), %rcx
    addq    %rax, %rcx
    movq    %rcx, -96(%rbp)     # right base

    # Step 1: flattening coefficient
    movq    -8(%rbp), %rcx
    addq    $2, %rcx            # count = n+2
    xorl    %edi, %edi          # index i = 0 corresponds to cell -1
    movq    -80(%rbp), %r12     # flat base

flat_loop:
    cmpq    %rcx, %rdi
    jge     flat_done

    movq    %rdi, %r9
    subq    $1, %r9             # c = i - 1

    movq    -16(%rbp), %rbx     # q base

    # p[c-1]
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm4

    # p[c+1]
    movq    %r9, %rax
    addq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm5

    subsd   %xmm4, %xmm5
    andpd   .Labsmask(%rip), %xmm5
    movsd   %xmm5, -104(%rbp)   # d1

    # p[c-2]
    movq    %r9, %rax
    subq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm4

    # p[c+2]
    movq    %r9, %rax
    addq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm5

    subsd   %xmm4, %xmm5
    andpd   .Labsmask(%rip), %xmm5
    movsd   %xmm5, -112(%rbp)   # d2

    # b = d1 / max(d2, 1e-99)
    movsd   -112(%rbp), %xmm6
    movsd   .L1e99(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   -104(%rbp), %xmm5
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -120(%rbp)   # b

    # gamma[c]
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $5, %rax
    movsd   (%rbx,%rax,8), %xmm6

    # p[c]
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    movsd   (%rbx,%rax,8), %xmm7

    mulsd   %xmm6, %xmm7
    movsd   -104(%rbp), %xmm5
    divsd   %xmm7, %xmm5
    movsd   %xmm5, -128(%rbp)   # z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   .L0p85(%rip), %xmm5
    subsd   -120(%rbp), %xmm5
    divsd   .L0p10(%rip), %xmm5
    movsd   .Lone(%rip), %xmm6
    minsd   %xmm6, %xmm5
    xorps   %xmm7, %xmm7
    maxsd   %xmm7, %xmm5
    movsd   %xmm5, -136(%rbp)   # a

    # g = 1
    movsd   .Lone(%rip), %xmm5
    movsd   %xmm5, -144(%rbp)   # g

    # u[c+1]
    movq    %r9, %rax
    addq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm4

    # u[c]
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm5

    comisd  %xmm5, %xmm4
    jae     skip_g_update

    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd   .L0p75(%rip), %xmm6
    subsd   -128(%rbp), %xmm6
    divsd   .L0p50(%rip), %xmm6
    movsd   .Lone(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   -136(%rbp), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   %xmm6, -144(%rbp)

skip_g_update:
    # flat[c] = min(1, g)
    movsd   .Lone(%rip), %xmm6
    movsd   -144(%rbp), %xmm5
    minsd   %xmm6, %xmm5
    movsd   %xmm5, (%r12,%rdi,8)

    incq    %rdi
    jmp     flat_loop
flat_done:

    # Step 2: face states
    movq    -8(%rbp), %rcx
    addq    $2, %rcx
    xorl    %edi, %edi
    movq    -88(%rbp), %r13     # left base
    movq    -96(%rbp), %r14     # right base
    movq    -16(%rbp), %rbx     # q base

state_loop:
    cmpq    %rcx, %rdi
    jge     state_done

    movq    %rdi, %r9
    subq    $1, %r9              # c

    xorl    %r10d, %r10d         # k

var_loop:
    cmpl    $7, %r10d
    jge     var_done

    # s0 = c-2
    movq    %r9, %rax
    subq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm0

    # s1 = c-1
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm1

    # s2 = c
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm2

    # s3 = c+1
    movq    %r9, %rax
    addq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm3

    # s4 = c+2
    movq    %r9, %rax
    addq    $2, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm4

    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5
    movsd   .Lseven(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Leleven(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -152(%rbp)   # R1

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   %xmm1, %xmm5
    xorpd   .Lsignmask(%rip), %xmm5
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -160(%rbp)   # R2

    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -168(%rbp)   # R3

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   %xmm0, %xmm5
    xorpd   .Lsignmask(%rip), %xmm5
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -176(%rbp)   # L1

    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5
    movsd   .Lfive(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -184(%rbp)   # L2

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   .Leleven(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lseven(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lsix(%rip), %xmm5
    movsd   %xmm5, -192(%rbp)   # L3

    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13div12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    subsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .L0p25(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -200(%rbp)   # b1

    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 0.25 * (s1 - s3)^2
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13div12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .L0p25(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -208(%rbp)   # b2

    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 0.25 * (3*s2 - 4*s3 + s4)^2
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13div12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .L0p25(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -216(%rbp)   # b3

    # tau = |b1 - b3|
    movsd   -200(%rbp), %xmm5
    subsd   -216(%rbp), %xmm5
    andpd   .Labsmask(%rip), %xmm5
    movsd   %xmm5, -224(%rbp)   # tau

    # ck = 1 + tau/(bk + 1e-36)
    movsd   -200(%rbp), %xmm5
    addsd   .L1e36(%rip), %xmm5
    movsd   -224(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, -232(%rbp)   # c1

    movsd   -208(%rbp), %xmm5
    addsd   .L1e36(%rip), %xmm5
    movsd   -224(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, -240(%rbp)   # c2

    movsd   -216(%rbp), %xmm5
    addsd   .L1e36(%rip), %xmm5
    movsd   -224(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, -248(%rbp)   # c3

    # Right weights
    movsd   .L0p1(%rip), %xmm5
    mulsd   -232(%rbp), %xmm5
    movsd   .L0p6(%rip), %xmm6
    mulsd   -240(%rbp), %xmm6
    movsd   .L0p3(%rip), %xmm7
    mulsd   -248(%rbp), %xmm7

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8

    mulsd   -152(%rbp), %xmm5
    mulsd   -160(%rbp), %xmm6
    mulsd   -168(%rbp), %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    divsd   %xmm8, %xmm5
    movsd   %xmm5, -256(%rbp)   # r

    # Left weights
    movsd   .L0p3(%rip), %xmm5
    mulsd   -232(%rbp), %xmm5
    movsd   .L0p6(%rip), %xmm6
    mulsd   -240(%rbp), %xmm6
    movsd   .L0p1(%rip), %xmm7
    mulsd   -248(%rbp), %xmm7

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8

    mulsd   -176(%rbp), %xmm5
    mulsd   -184(%rbp), %xmm6
    mulsd   -192(%rbp), %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    divsd   %xmm8, %xmm5
    movsd   %xmm5, -264(%rbp)   # l

    # Apply flat: l = flat[c]*l + (1-flat[c])*s2
    movsd   (%r12,%rdi,8), %xmm6
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   -264(%rbp), %xmm6
    mulsd   %xmm2, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -264(%rbp)

    # r = flat[c]*r + (1-flat[c])*s2
    movsd   (%r12,%rdi,8), %xmm6
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   -256(%rbp), %xmm6
    mulsd   %xmm2, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -256(%rbp)

    # Check (r - s2)*(s2 - l) <= 0
    movsd   -256(%rbp), %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
    subsd   -264(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    xorps   %xmm7, %xmm7
    comisd  %xmm7, %xmm5
    ja      skip_clamp

    movsd   %xmm2, -264(%rbp)
    movsd   %xmm2, -256(%rbp)

skip_clamp:
    # Store left[c][k] and right[c][k]
    movq    %rdi, %rax
    imulq   $7, %rax
    addq    %r10, %rax
    movsd   -264(%rbp), %xmm5
    movsd   %xmm5, (%r13,%rax,8)
    movsd   -256(%rbp), %xmm5
    movsd   %xmm5, (%r14,%rax,8)

    incq    %r10
    jmp     var_loop
var_done:

    # Apply rho=max(rho, smalldens), p=max(p, smallpres)
    movq    %rdi, %rax
    imulq   $7, %rax

    # left rho
    movsd   (%r13,%rax,8), %xmm5
    movsd   -48(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, (%r13,%rax,8)

    # right rho
    movsd   (%r14,%rax,8), %xmm5
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, (%r14,%rax,8)

    # left p
    leaq    4(%rax), %rbx
    movsd   (%r13,%rbx,8), %xmm5
    movsd   -56(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, (%r13,%rbx,8)

    # right p
    movsd   (%r14,%rbx,8), %xmm5
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, (%r14,%rbx,8)

    incq    %rdi
    jmp     state_loop
state_done:

    # Step 3 & 4: Riemann flux and viscosity
    movq    -8(%rbp), %rcx
    xorl    %edi, %edi
    movq    -88(%rbp), %r13
    movq    -96(%rbp), %r14
    movq    -16(%rbp), %rbx

flux_loop:
    cmpq    %rcx, %rdi
    jge     flux_done

    movq    %rdi, %r9            # f
    movq    %r9, %r10            # index for right = f
    leaq    1(%r9), %r11         # index for left = f+1

    # Load L state (right[f-1])
    movq    %r10, %rax
    imulq   $7, %rax
    movsd   (%r14,%rax,8), %xmm0   # rho_L
    movsd   8(%r14,%rax,8), %xmm1  # u_L
    movsd   16(%r14,%rax,8), %xmm2 # v_L
    movsd   24(%r14,%rax,8), %xmm3 # w_L
    movsd   32(%r14,%rax,8), %xmm4 # p_L
    movsd   40(%r14,%rax,8), %xmm5 # gamma_L
    movsd   48(%r14,%rax,8), %xmm6 # re_L

    # Load R state (left[f])
    movq    %r11, %rax
    imulq   $7, %rax
    movsd   (%r13,%rax,8), %xmm8   # rho_R
    movsd   8(%r13,%rax,8), %xmm9  # u_R
    movsd   16(%r13,%rax,8), %xmm10# v_R
    movsd   24(%r13,%rax,8), %xmm11# w_R
    movsd   32(%r13,%rax,8), %xmm12# p_R
    movsd   40(%r13,%rax,8), %xmm13# gamma_R
    movsd   48(%r13,%rax,8), %xmm14# re_R

    # Check min < tiny
    movsd   -40(%rbp), %xmm15
    movsd   %xmm0, %xmm7
    minsd   %xmm8, %xmm7
    minsd   %xmm4, %xmm7
    minsd   %xmm12, %xmm7
    comisd  %xmm15, %xmm7
    jb      zero_flux

    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm7
    movsd   %xmm7, -272(%rbp)

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   %xmm13, %xmm7
    mulsd   %xmm12, %xmm7
    divsd   %xmm8, %xmm7
    sqrtsd  %xmm7, %xmm7
    movsd   %xmm7, -280(%rbp)

    # SL = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm7
    subsd   -272(%rbp), %xmm7
    movsd   %xmm9, %xmm15
    subsd   -280(%rbp), %xmm15
    minsd   %xmm15, %xmm7
    movsd   %xmm7, -288(%rbp)

    # SR = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm7
    addsd   -272(%rbp), %xmm7
    movsd   %xmm9, %xmm15
    addsd   -280(%rbp), %xmm15
    maxsd   %xmm15, %xmm7
    movsd   %xmm7, -296(%rbp)

    # Build U_L
    movsd   %xmm0, -304(%rbp)    # rhoL
    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -312(%rbp)    # rhoL*uL
    movsd   %xmm0, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, -320(%rbp)    # rhoL*vL
    movsd   %xmm0, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, -328(%rbp)    # rhoL*wL

    movsd   %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm7
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   .L0p5(%rip), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -336(%rbp)    # U_L[4]

    # Build F_L
    movsd   -304(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -344(%rbp)    # F_L0
    movsd   -312(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, -352(%rbp)    # F_L1
    movsd   -320(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -360(%rbp)    # F_L2
    movsd   -328(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -368(%rbp)    # F_L3
    movsd   -336(%rbp), %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -376(%rbp)    # F_L4

    # Build U_R
    movsd   %xmm8, -384(%rbp)    # rhoR
    movsd   %xmm8, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -392(%rbp)    # rhoR*uR
    movsd   %xmm8, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, -400(%rbp)    # rhoR*vR
    movsd   %xmm8, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, -408(%rbp)    # rhoR*wR

    movsd   %xmm9, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm7
    movsd   %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm7
    mulsd   %xmm8, %xmm7
    mulsd   .L0p5(%rip), %xmm7
    addsd   %xmm14, %xmm7
    movsd   %xmm7, -416(%rbp)    # U_R[4]

    # Build F_R
    movsd   -384(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -424(%rbp)    # F_R0
    movsd   -392(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    addsd   %xmm12, %xmm7
    movsd   %xmm7, -432(%rbp)    # F_R1
    movsd   -400(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -440(%rbp)    # F_R2
    movsd   -408(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -448(%rbp)    # F_R3
    movsd   -416(%rbp), %xmm7
    addsd   %xmm12, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm7, -456(%rbp)    # F_R4

    # Check hybrid
    cmpq    $0, -32(%rbp)
    je      not_hybrid

    movq    -24(%rbp), %rbx
    movq    (%rbx,%r9,8), %rax
    testq   %rax, %rax
    jne     hybrid_yes
    movq    8(%rbx,%r9,8), %rax
    testq   %rax, %rax
    je      not_hybrid

hybrid_yes:
    # Use HLL flux if SL > 0 or SR < 0, else weighted
    movsd   -288(%rbp), %xmm7
    xorps   %xmm15, %xmm15
    comisd  %xmm15, %xmm7
    ja      use_FL

    movsd   -296(%rbp), %xmm7
    comisd  %xmm15, %xmm7
    jb      use_FR

    # Weighted flux
    # component 0
    movsd   -296(%rbp), %xmm0
    mulsd   -344(%rbp), %xmm0
    movsd   -288(%rbp), %xmm1
    mulsd   -424(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -296(%rbp), %xmm1
    mulsd   -288(%rbp), %xmm1
    movsd   -384(%rbp), %xmm2
    subsd   -304(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -296(%rbp), %xmm1
    subsd   -288(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rdi,8)

    # component 1
    movsd   -296(%rbp), %xmm0
    mulsd   -352(%rbp), %xmm0
    movsd   -288(%rbp), %xmm1
    mulsd   -432(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -296(%rbp), %xmm1
    mulsd   -288(%rbp), %xmm1
    movsd   -392(%rbp), %xmm2
    subsd   -312(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -296(%rbp), %xmm1
    subsd   -288(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r8,%rdi,8)

    # component 2
    movsd   -296(%rbp), %xmm0
    mulsd   -360(%rbp), %xmm0
    movsd   -288(%rbp), %xmm1
    mulsd   -440(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -296(%rbp), %xmm1
    mulsd   -288(%rbp), %xmm1
    movsd   -400(%rbp), %xmm2
    subsd   -320(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -296(%rbp), %xmm1
    subsd   -288(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r8,%rdi,8)

    # component 3
    movsd   -296(%rbp), %xmm0
    mulsd   -368(%rbp), %xmm0
    movsd   -288(%rbp), %xmm1
    mulsd   -448(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -296(%rbp), %xmm1
    mulsd   -288(%rbp), %xmm1
    movsd   -408(%rbp), %xmm2
    subsd   -328(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -296(%rbp), %xmm1
    subsd   -288(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r8,%rdi,8)

    # component 4
    movsd   -296(%rbp), %xmm0
    mulsd   -376(%rbp), %xmm0
    movsd   -288(%rbp), %xmm1
    mulsd   -456(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -296(%rbp), %xmm1
    mulsd   -288(%rbp), %xmm1
    movsd   -416(%rbp), %xmm2
    subsd   -336(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -296(%rbp), %xmm1
    subsd   -288(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r8,%rdi,8)

    jmp     after_viscosity

use_FL:
    movsd   -344(%rbp), %xmm0
    movsd   %xmm0, (%r8,%rdi,8)
    movsd   -352(%rbp), %xmm0
    movsd   %xmm0, 8(%r8,%rdi,8)
    movsd   -360(%rbp), %xmm0
    movsd   %xmm0, 16(%r8,%rdi,8)
    movsd   -368(%rbp), %xmm0
    movsd   %xmm0, 24(%r8,%rdi,8)
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, 32(%r8,%rdi,8)
    jmp     after_viscosity

use_FR:
    movsd   -424(%rbp), %xmm0
    movsd   %xmm0, (%r8,%rdi,8)
    movsd   -432(%rbp), %xmm0
    movsd   %xmm0, 8(%r8,%rdi,8)
    movsd   -440(%rbp), %xmm0
    movsd   %xmm0, 16(%r8,%rdi,8)
    movsd   -448(%rbp), %xmm0
    movsd   %xmm0, 24(%r8,%rdi,8)
    movsd   -456(%rbp), %xmm0
    movsd   %xmm0, 32(%r8,%rdi,8)
    jmp     after_viscosity

not_hybrid:
    movsd   -288(%rbp), %xmm7
    xorps   %xmm15, %xmm15
    comisd  %xmm15, %xmm7
    jae     use_FL

    movsd   -296(%rbp), %xmm7
    comisd  %xmm15, %xmm7
    jb      use_FR

    # HLLC
    # lm = rho_L * (SL - u_L)
    movsd   %xmm0, %xmm7
    movsd   -288(%rbp), %xmm8
    subsd   %xmm1, %xmm8
    mulsd   %xmm7, %xmm8
    movsd   %xmm8, -464(%rbp)

    # rm = rho_R * (SR - u_R)
    movsd   %xmm8, %xmm7
    movsd   -296(%rbp), %xmm8
    subsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm7
    movsd   %xmm7, -472(%rbp)

    # qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm)
    movsd   -472(%rbp), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   -464(%rbp), %xmm8
    mulsd   %xmm1, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    subsd   %xmm12, %xmm7
    movsd   -472(%rbp), %xmm8
    subsd   -464(%rbp), %xmm8
    divsd   %xmm8, %xmm7
    movsd   %xmm7, -480(%rbp)

    # ps = lm*(qs - u_L) + p_L
    movsd   -464(%rbp), %xmm8
    movsd   -480(%rbp), %xmm7
    subsd   %xmm1, %xmm7
    mulsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, -488(%rbp)

    # Select K
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -480(%rbp)
    jb      use_R_K

    # K = L
    movsd   %xmm0, %xmm7          # rhoK
    movsd   %xmm1, %xmm8          # uK
    movsd   %xmm2, %xmm9          # vK
    movsd   %xmm3, %xmm10         # wK
    movsd   %xmm4, %xmm11         # pK
    movsd   -336(%rbp), %xmm12    # UK4
    movsd   -288(%rbp), %xmm13    # S
    movsd   -344(%rbp), %xmm14    # FK0
    jmp     hllc_compute

use_R_K:
    movsd   %xmm8, %xmm7
    movsd   %xmm9, %xmm8
    movsd   %xmm10, %xmm9
    movsd   %xmm11, %xmm10
    movsd   %xmm12, %xmm11
    movsd   -416(%rbp), %xmm12
    movsd   -296(%rbp), %xmm13
    movsd   -424(%rbp), %xmm14

hllc_compute:
    # nk = S - uK, dk = S - qs
    movsd   %xmm13, %xmm15
    subsd   %xmm8, %xmm15         # nk
    movsd   %xmm13, %xmm0
    subsd   -480(%rbp), %xmm0     # dk

    # Us0 = rhoK * nk / dk
    movsd   %xmm7, %xmm1
    mulsd   %xmm15, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -496(%rbp)

    # Us1 = Us0 * qs
    movsd   %xmm1, %xmm2
    mulsd   -480(%rbp), %xmm2
    movsd   %xmm2, -504(%rbp)

    # Us2 = rhoK*vK * nk / dk
    movsd   %xmm7, %xmm2
    mulsd   %xmm9, %xmm2
    mulsd   %xmm15, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -512(%rbp)

    # Us3 = rhoK*wK * nk / dk
    movsd   %xmm7, %xmm2
    mulsd   %xmm10, %xmm2
    mulsd   %xmm15, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -520(%rbp)

    # Us4 = (UK4*nk + ps*qs - pK*uK) / dk
    movsd   %xmm12, %xmm2
    mulsd   %xmm15, %xmm2
    movsd   -488(%rbp), %xmm3
    mulsd   -480(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm11, %xmm3
    mulsd   %xmm8, %xmm3
    subsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -528(%rbp)

    # F = FK + S*(Us - UK)
    # comp0: FK0 + S*(Us0 - rhoK)
    movsd   %xmm14, %xmm0
    movsd   -496(%rbp), %xmm1
    subsd   %xmm7, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%rdi,8)

    # comp1: need FK1 and UK1
    # Reconstruct FK1 and UK1 based on K
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -480(%rbp)
    jb      calc_R1
    movsd   -352(%rbp), %xmm0    # FK1_L
    movsd   %xmm7, %xmm1
    mulsd   %xmm8, %xmm1         # UK1
    jmp     calc_flux1_done
calc_R1:
    movsd   -432(%rbp), %xmm0    # FK1_R
    movsd   %xmm7, %xmm1
    mulsd   %xmm8, %xmm1
calc_flux1_done:
    movsd   -504(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 8(%r8,%rdi,8)

    # comp2
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -480(%rbp)
    jb      calc_R2
    movsd   -360(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm9, %xmm1
    jmp     calc_flux2_done
calc_R2:
    movsd   -440(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm9, %xmm1
calc_flux2_done:
    movsd   -512(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%r8,%rdi,8)

    # comp3
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -480(%rbp)
    jb      calc_R3
    movsd   -368(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm10, %xmm1
    jmp     calc_flux3_done
calc_R3:
    movsd   -448(%rbp), %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm10, %xmm1
calc_flux3_done:
    movsd   -520(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%r8,%rdi,8)

    # comp4
    xorps   %xmm15, %xmm15
    comisd  %xmm15, -480(%rbp)
    jb      calc_R4
    movsd   -376(%rbp), %xmm0
    movsd   %xmm12, %xmm1
    jmp     calc_flux4_done
calc_R4:
    movsd   -456(%rbp), %xmm0
    movsd   %xmm12, %xmm1
calc_flux4_done:
    movsd   -528(%rbp), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, 32(%r8,%rdi,8)

    jmp     after_viscosity

zero_flux:
    movq    $0, (%r8,%rdi,8)
    movq    $0, 8(%r8,%rdi,8)
    movq    $0, 16(%r8,%rdi,8)
    movq    $0, 24(%r8,%rdi,8)
    movq    $0, 32(%r8,%rdi,8)

after_viscosity:
    # Step 4: artificial viscosity
    movsd   -64(%rbp), %xmm15
    xorps   %xmm14, %xmm14
    ucomisd %xmm14, %xmm15
    je      skip_visc

    movq    -16(%rbp), %rbx

    # u_A = q[7*((f-1)+3)+1]
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm0

    # u_B = q[7*(f+3)+1]
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    movsd   (%rbx,%rax,8), %xmm1

    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    xorps   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    mulsd   -64(%rbp), %xmm2
    movsd   %xmm2, -536(%rbp)   # nu

    # Build C_A
    movq    %r9, %rax
    subq    $1, %rax
    addq    $3, %rax
    imulq   $7, %rax
    movsd   (%rbx,%rax,8), %xmm0    # rho_A
    movsd   8(%rbx,%rax,8), %xmm1   # u_A
    movsd   16(%rbx,%rax,8), %xmm2  # v_A
    movsd   24(%rbx,%rax,8), %xmm3  # w_A
    movsd   48(%rbx,%rax,8), %xmm4  # re_A

    movsd   %xmm0, -544(%rbp)    # C_A0
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -552(%rbp)    # C_A1
    movsd   %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -560(%rbp)    # C_A2
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -568(%rbp)    # C_A3

    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   .L0p5(%rip), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -576(%rbp)    # C_A4

    # Build C_B
    movq    %r9, %rax
    addq    $3, %rax
    imulq   $7, %rax
    movsd   (%rbx,%rax,8), %xmm0    # rho_B
    movsd   8(%rbx,%rax,8), %xmm1   # u_B
    movsd   16(%rbx,%rax,8), %xmm2  # v_B
    movsd   24(%rbx,%rax,8), %xmm3  # w_B
    movsd   48(%rbx,%rax,8), %xmm4  # re_B

    movsd   %xmm0, -584(%rbp)    # C_B0
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -592(%rbp)    # C_B1
    movsd   %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -600(%rbp)    # C_B2
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -608(%rbp)    # C_B3

    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   .L0p5(%rip), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -616(%rbp)    # C_B4

    # F += nu*(C_A - C_B)
    movsd   -536(%rbp), %xmm7
    movsd   -544(%rbp), %xmm0
    subsd   -584(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   (%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%rdi,8)

    movsd   -552(%rbp), %xmm0
    subsd   -592(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   8(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r8,%rdi,8)

    movsd   -560(%rbp), %xmm0
    subsd   -600(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   16(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r8,%rdi,8)

    movsd   -568(%rbp), %xmm0
    subsd   -608(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   24(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r8,%rdi,8)

    movsd   -576(%rbp), %xmm0
    subsd   -616(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   32(%r8,%rdi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r8,%rdi,8)

skip_visc:
    incq    %rdi
    jmp     flux_loop
flux_done:

    # Epilogue
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.Labsmask:  .quad 0x7fffffffffffffff
.Lsignmask: .quad 0x8000000000000000
.L1e99:     .double 1e-99
.L0p85:     .double 0.85
.L0p10:     .double 0.10
.Lone:      .double 1.0
.L0p75:     .double 0.75
.L0p50:     .double 0.50
.Lseven:    .double 7.0
.Leleven:   .double 11.0
.Lsix:      .double 6.0
.Lfive:     .double 5.0
.L13div12:  .double 1.0833333333333333
.L0p25:     .double 0.25
.L1e36:     .double 1e-36
.L0p1:      .double 0.1
.L0p3:      .double 0.3
.L0p6:      .double 0.6
.L0p5:      .double 0.5
