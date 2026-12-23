    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $64, %rsp              # stack for locals

    # Save arguments
    movq    %rdi, -64(%rbp)        # n
    movq    %rsi, -72(%rbp)        # q
    movq    %rdx, -80(%rbp)        # flat

    # Constants
    movsd   .LC0(%rip), %xmm15     # 1.0
    movsd   .LC1(%rip), %xmm14     # 0.85
    movsd   .LC2(%rip), %xmm13     # 0.75
    movsd   .LC3(%rip), %xmm12     # 0.25
    movsd   .LC4(%rip), %xmm11     # 1e-99
    movsd   .LC5(%rip), %xmm10     # 0.0

    xorq    %r12, %r12             # i = 0
    movq    -64(%rbp), %rax
    testq   %rax, %rax
    jle     .Lend

.Louter_loop:
    # Initialize m = 1.0
    movsd   %xmm15, -8(%rbp)       # m

    # Loop ii from i-1 to i+1
    leaq    -1(%r12), %r13         # ii = i-1
    leaq    2(%r12), %r14          # ii_max = i+2

.Linner_loop:
    # Compute offsets: q[7*(ii+3)+v]
    leaq    3(%r13), %rax          # ii+3
    imulq   $7, %rax, %rax
    movq    -72(%rbp), %rbx        # q base
    leaq    (%rbx,%rax,8), %rax    # q + 7*(ii+3)*8

    # Load pressures: P[ii+1], P[ii-1], P[ii+2], P[ii-2]
    # P[ii+1] at offset (ii+1+3)*7 + PRES = (ii+4)*7
    leaq    4(%r13), %rcx
    imulq   $7, %rcx, %rcx
    movsd   (%rbx,%rcx,8), %xmm0   # dp = P[ii+1]

    # P[ii-1] at offset (ii-1+3)*7 = (ii+2)*7
    leaq    2(%r13), %rcx
    imulq   $7, %rcx, %rcx
    subsd   (%rbx,%rcx,8), %xmm0   # dp -= P[ii-1]

    # dp2 = P[ii+2] - P[ii-2]
    leaq    5(%r13), %rcx
    imulq   $7, %rcx, %rcx
    movaps  %xmm0, %xmm1
    movsd   (%rbx,%rcx,8), %xmm1   # P[ii+2]
    leaq    1(%r13), %rcx
    imulq   $7, %rcx, %rcx
    subsd   (%rbx,%rcx,8), %xmm1   # dp2 = P[ii+2] - P[ii-2]

    # ad = |dp|
    movapd  %xmm0, %xmm2
    andps   .LC6(%rip), %xmm2      # clear sign bit
    # ad2 = |dp2|
    movapd  %xmm1, %xmm3
    andps   .LC6(%rip), %xmm3

    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movapd  %xmm3, %xmm4
    ucomisd %xmm3, %xmm11          # 1e-99 < ad2?
    jae     .Luse_eps
    divsd   %xmm3, %xmm0           # beta = dp/ad2 (use original dp sign? actually use ad)
    jmp     .Lbeta_done
.Luse_eps:
    divsd   %xmm11, %xmm2          # beta = ad / 1e-99
.Lbeta_done:
    movapd  %xmm2, %xmm5           # xmm5 = beta

    # z = ad / (GAMC * PRES) at ii
    # Load GAMC (index 5) and PRES (index 4) at cell ii
    leaq    3(%r13), %rax
    imulq   $7, %rax, %rax
    movq    -72(%rbp), %rbx
    movsd   (%rbx,%rax,8), %xmm6   # PRES
    leaq    8(%rbx,%rax,8), %rcx
    movsd   (%rcx), %xmm7          # GAMC (index 5)
    mulsd   %xmm7, %xmm6           # GAMC * PRES
    divsd   %xmm6, %xmm2           # z = ad / (GAMC*PRES)

    # f = (0.85 - beta) / (0.85 - 0.75)
    movapd  %xmm14, %xmm8
    subsd   %xmm5, %xmm8           # 0.85 - beta
    movapd  %xmm14, %xmm9
    subsd   %xmm13, %xmm9          # 0.85 - 0.75 = 0.1
    divsd   %xmm9, %xmm8           # f

    # f = min(f, 1.0)
    minsd   %xmm15, %xmm8

    # f = max(f, 0.0)
    maxsd   %xmm10, %xmm8

    # Check velocity condition
    # VELX at ii+1 vs ii-1
    leaq    4(%r13), %rax
    imulq   $7, %rax, %rax
    movq    -72(%rbp), %rbx
    movsd   (%rbx,%rax,8), %xmm0   # VELX[ii+1]
    leaq    2(%r13), %rax
    imulq   $7, %rax, %rax
    movsd   (%rbx,%rax,8), %xmm1   # VELX[ii-1]
    ucomisd %xmm1, %xmm0           # compare ii+1 < ii-1?
    jae     .Lset_one

    # If velocity decreasing:
    # fz = (0.75 - z) / (0.75 - 0.25)
    movapd  %xmm13, %xmm9
    subsd   %xmm2, %xmm9           # 0.75 - z
    movapd  %xmm13, %xmm1
    subsd   %xmm12, %xmm1          # 0.75 - 0.25 = 0.5
    divsd   %xmm1, %xmm9           # fz
    minsd   %xmm15, %xmm9          # min(fz, 1.0)
    maxsd   %xmm9, %xmm8           # f = max(f, fz)
    jmp     .Lf_done

.Lset_one:
    movsd   %xmm15, %xmm8          # f = 1.0

.Lf_done:
    # m = min(m, f)
    minsd   %xmm8, -8(%rbp)

    # Next ii
    incq    %r13
    cmpq    %r14, %r13
    jl      .Linner_loop

    # Store m to flat[i]
    movq    -80(%rbp), %rax
    movsd   -8(%rbp), %xmm0
    movsd   %xmm0, (%rax,%r12,8)

    # Increment i
    incq    %r12
    cmpq    -64(%rbp), %r12
    jl      .Louter_loop

.Lend:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0: .double 1.0
.LC1: .double 0.85
.LC2: .double 0.75
.LC3: .double 0.25
.LC4: .double 1e-99
.LC5: .double 0.0
.LC6: .quad 0x7fffffffffffffff
    .size spark_flattening, .-spark_flattening
