    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $320, %rsp

    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = tiny, r9 = smalldens
    # stack: 16(%rbp) = smallpres, 24(%rbp) = cvisc, 32(%rbp) = flux

    movq %rdi, %r15               # n
    movq %rsi, %r12               # q base (preserved)
    movq %rdx, %r13               # shock base (preserved)
    movl %ecx, %r14d              # hybrid (0 or 1)
    movsd %xmm0, -8(%rbp)         # tiny
    movsd %xmm1, -16(%rbp)        # smalldens

    # Allocate flat array: n+2 elements (indices -1..n) -> store on stack
    leaq 2(%r15), %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %rbx               # flat array base

    # Allocate left/right arrays: n+2 cells x 7 doubles each -> 2*(n+2)*7*8 bytes
    leaq 2(%r15), %rax
    imulq $7, %rax, %rax
    shlq $4, %rax                 # * 16 for left+right
    subq %rax, %rsp
    movq %rsp, %rsi               # left array base
    movq %rsp, %rdi
    addq $56, %rax                # right array base
    # Actually allocate properly: left = rsp, right = rsp + half
    movq %rsp, %rsi
    movq %rsp, %rax
    leaq 2(%r15), %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movq %rax, %rdi               # right array base

    # ---------- Step 1: compute flattening coefficients ----------
    movq $-1, %r11                # c
flat_loop:
    movq %r11, %rax
    addq $1, %rax
    shlq $3, %rax
    addq %rbx, %rax               # address of flat[c]
    
    movsd .Lone, %xmm15           # m = 1.0

    # for j = c-1, c, c+1
    leaq -1(%r11), %r10
    movq $3, %r9d                 # counter
flat_j_loop:
    # Compute q pointer for cell j: q + 7*(j+4)
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    addq %r12, %rax               # base address for cell j

    # d1 = |p[j+1] - p[j-1]|  (pressure offset = 32 bytes)
    movsd 32+56(%rax), %xmm0      # p[j+1]
    movsd 32-56(%rax), %xmm1      # p[j-1]
    subsd %xmm1, %xmm0
    andpd .Labsmask, %xmm0        # d1 in xmm0

    # d2 = |p[j+2] - p[j-2]|
    movsd 32+112(%rax), %xmm1     # p[j+2]
    movsd 32-112(%rax), %xmm2     # p[j-2]
    subsd %xmm2, %xmm1
    andpd .Labsmask, %xmm1        # d2 in xmm1

    # beta = d1 / max(d2, 1e-99)
    movsd .Ltiny2, %xmm2
    maxsd %xmm2, %xmm1
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3            # beta in xmm3

    # z = d1 / (gamma[j] * p[j])
    movsd 40(%rax), %xmm1         # gamma[j]
    mulsd 32(%rax), %xmm1         # gamma*p
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4            # z in xmm4

    # g = max(0, min(1, (0.85 - beta)/(0.85-0.75)))
    movsd .Lp85, %xmm1
    subsd %xmm3, %xmm1            # 0.85 - beta
    movsd .Lp10, %xmm2
    divsd %xmm2, %xmm1            # /0.10
    movsd .Lone, %xmm2
    minsd %xmm2, %xmm1
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm1            # g in xmm1

    # check u[j+1] < u[j-1]  (u offset = 8)
    movsd 8+56(%rax), %xmm5       # u[j+1]
    movsd 8-56(%rax), %xmm6       # u[j-1]
    ucomisd %xmm6, %xmm5
    jb .Luse_g_z
    movsd .Lone, %xmm1            # g = 1
    jmp .Lg_done
.Luse_g_z:
    # g = max(g, min(1, (0.75 - z)/(0.75-0.25)))
    movsd .Lp75, %xmm3
    subsd %xmm4, %xmm3
    movsd .Lp50, %xmm4
    divsd %xmm4, %xmm3
    movsd .Lone, %xmm4
    minsd %xmm4, %xmm3
    xorps %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    maxsd %xmm3, %xmm1
.Lg_done:
    # m = min(m, g)
    minsd %xmm1, %xmm15

    incq %r10
    decq %r9d
    jnz .Lflat_j_loop

    movsd %xmm15, (%rax)          # store flat[c]

    incq %r11
    cmpq %r15, %r11
    jle .Lflat_loop

    # ---------- Step 2: face states ----------
    movq $-1, %r11                # c
state_loop:
    # Compute base pointers for cell c
    movq %r11, %rax
    addq $1, %rax
    imulq $56, %rax, %rcx        # offset = (c+1)*56
    movq %rsi, %r8
    addq %rcx, %r8               # left base for cell c
    movq %rdi, %r9
    addq %rcx, %r9               # right base for cell c

    # load flat[c]
    movq %r11, %rax
    addq $1, %rax
    shlq $3, %rax
    movsd (%rbx,%rax), %xmm15

    xorl %r10d, %r10d            # k = 0
k_loop:
    # Load s0..s4 for variable k
    # s0 = q[7*(c-2+4)+k] = q[7*(c+2)+k]
    movq %r11, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    addq %r10, %rax
    movsd (%r12,%rax,8), %xmm0    # s0

    movq %r11, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    addq %r10, %rax
    movsd (%r12,%rax,8), %xmm1    # s1

    movq %r11, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    addq %r10, %rax
    movsd (%r12,%rax,8), %xmm2    # s2

    movq %r11, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    addq %r10, %rax
    movsd (%r12,%rax,8), %xmm3    # s3

    movq %r11, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    addq %r10, %rax
    movsd (%r12,%rax,8), %xmm4    # s4

    # Compute b1, b2, b3
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    addsd %xmm6, %xmm6            # 2s1
    subsd %xmm6, %xmm5            # s0-2s1
    addsd %xmm2, %xmm5            # s0-2s1+s2
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm5            # square
    movsd .L13_12, %xmm6
    mulsd %xmm6, %xmm5            # 13/12 * square

    movapd %xmm0, %xmm6
    movapd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7            # 4s1
    subsd %xmm7, %xmm6            # s0-4s1
    movapd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7            # 4s2, but we need 3s2, so:
    subsd %xmm2, %xmm7            # 3s2
    addsd %xmm7, %xmm6            # s0-4s1+3s2
    movapd %xmm6, %xmm7
    mulsd %xmm7, %xmm6            # square
    movsd .L1_4, %xmm7
    mulsd %xmm7, %xmm6            # 1/4 * square
    addsd %xmm6, %xmm5            # b1 in xmm5

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movapd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    addsd %xmm7, %xmm7            # 2s2
    subsd %xmm7, %xmm6            # s1-2s2
    addsd %xmm3, %xmm6            # +s3
    movapd %xmm6, %xmm7
    mulsd %xmm7, %xmm6            # square
    movsd .L13_12, %xmm7
    mulsd %xmm7, %xmm6            # 13/12 * square

    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7            # s1-s3
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm7            # square
    movsd .L1_4, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6            # b2 in xmm6

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movapd %xmm2, %xmm7
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8            # 2s3
    subsd %xmm8, %xmm7            # s2-2s3
    addsd %xmm4, %xmm7            # +s4
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm7            # square
    movsd .L13_12, %xmm8
    mulsd %xmm8, %xmm7            # 13/12 * square

    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm2, %xmm8            # 3s2
    movapd %xmm3, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm9            # 4s3
    subsd %xmm9, %xmm8            # 3s2-4s3
    addsd %xmm4, %xmm8            # +s4
    movapd %xmm8, %xmm9
    mulsd %xmm9, %xmm8            # square
    movsd .L1_4, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7            # b3 in xmm7

    # tau = |b1-b3|
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .Labsmask, %xmm8        # tau

    # c1 = 1 + tau/(b1+1e-36)
    movapd %xmm5, %xmm9
    addsd .L1e36, %xmm9
    movapd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .Lone, %xmm10           # c1

    # c2
    movapd %xmm6, %xmm9
    addsd .L1e36, %xmm9
    movapd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd .Lone, %xmm11           # c2

    # c3
    movapd %xmm7, %xmm9
    addsd .L1e36, %xmm9
    movapd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd .Lone, %xmm12           # c3

    # Right weights: d=(0.1,0.6,0.3)
    movapd %xmm10, %xmm13
    mulsd .Lp1, %xmm13            # a1
    movapd %xmm11, %xmm14
    mulsd .Lp6, %xmm14            # a2
    movapd %xmm12, %xmm0
    mulsd .Lp3, %xmm0             # a3
    movapd %xmm13, %xmm1
    addsd %xmm14, %xmm1
    addsd %xmm0, %xmm1            # sum
    movapd %xmm13, %xmm2
    divsd %xmm1, %xmm2            # w1
    movapd %xmm14, %xmm3
    divsd %xmm1, %xmm3            # w2
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4            # w3

    # r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    movapd %xmm0, %xmm5
    addsd %xmm0, %xmm5            # 2s0
    movapd %xmm1, %xmm6
    movsd .L7, %xmm7
    mulsd %xmm7, %xmm6            # 7s1
    subsd %xmm6, %xmm5            # 2s0-7s1
    movapd %xmm2, %xmm6
    movsd .L11, %xmm7
    mulsd %xmm7, %xmm6            # 11s2
    addsd %xmm6, %xmm5            # +11s2
    movsd .Lone6, %xmm6
    mulsd %xmm6, %xmm5            # /6
    mulsd %xmm2, %xmm5            # *w1

    movapd %xmm1, %xmm6
    xorps %xmm7, %xmm7
    subsd %xmm7, %xmm6            # -s1
    movapd %xmm2, %xmm7
    movsd .L5, %xmm8
    mulsd %xmm8, %xmm7            # 5s2
    addsd %xmm7, %xmm6            # -s1+5s2
    movapd %xmm3, %xmm7
    addsd %xmm7, %xmm7            # 2s3
    addsd %xmm7, %xmm6            # -s1+5s2+2s3
    movsd .Lone6, %xmm7
    mulsd %xmm7, %xmm6            # /6
    mulsd %xmm3, %xmm6            # *w2
    addsd %xmm6, %xmm5            # sum

    movapd %xmm2, %xmm6
    addsd %xmm6, %xmm6            # 2s2
    movapd %xmm3, %xmm7
    movsd .L5, %xmm8
    mulsd %xmm8, %xmm7            # 5s3
    addsd %xmm7, %xmm6            # 2s2+5s3
    subsd %xmm4, %xmm6            # -s4
    movsd .Lone6, %xmm7
    mulsd %xmm7, %xmm6            # /6
    mulsd %xmm4, %xmm6            # *w3
    addsd %xmm6, %xmm5            # r in xmm5

    # Left weights: d=(0.3,0.6,0.1)
    movapd %xmm10, %xmm13
    mulsd .Lp3, %xmm13            # a1
    movapd %xmm11, %xmm14
    mulsd .Lp6, %xmm14            # a2
    movapd %xmm12, %xmm0
    mulsd .Lp1, %xmm0             # a3
    movapd %xmm13, %xmm1
    addsd %xmm14, %xmm1
    addsd %xmm0, %xmm1            # sum
    movapd %xmm13, %xmm2
    divsd %xmm1, %xmm2            # w1
    movapd %xmm14, %xmm3
    divsd %xmm1, %xmm3            # w2
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4            # w3

    # l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    movapd %xmm0, %xmm6
    xorps %xmm7, %xmm7
    subsd %xmm7, %xmm6            # -s0
    movapd %xmm1, %xmm7
    movsd .L5, %xmm8
    mulsd %xmm8, %xmm7            # 5s1
    addsd %xmm7, %xmm6            # -s0+5s1
    movapd %xmm2, %xmm7
    addsd %xmm7, %xmm7            # 2s2
    addsd %xmm7, %xmm6            # -s0+5s1+2s2
    movsd .Lone6, %xmm7
    mulsd %xmm7, %xmm6            # /6
    mulsd %xmm2, %xmm6            # *w1

    movapd %xmm1, %xmm7
    addsd %xmm7, %xmm7            # 2s1
    movapd %xmm2, %xmm8
    movsd .L5, %xmm9
    mulsd %xmm9, %xmm8            # 5s2
    addsd %xmm8, %xmm7            # 2s1+5s2
    subsd %xmm3, %xmm7            # -s3
    movsd .Lone6, %xmm8
    mulsd %xmm8, %xmm7            # /6
    mulsd %xmm3, %xmm7            # *w2
    addsd %xmm7, %xmm6            # sum

    movapd %xmm2, %xmm7
    movsd .L11, %xmm8
    mulsd %xmm8, %xmm7            # 11s2
    movapd %xmm3, %xmm8
    movsd .L7, %xmm9
    mulsd %xmm9, %xmm8            # 7s3
    subsd %xmm8, %xmm7            # 11s2-7s3
    movapd %xmm4, %xmm8
    addsd %xmm8, %xmm8            # 2s4
    addsd %xmm8, %xmm7            # +2s4
    movsd .Lone6, %xmm8
    mulsd %xmm8, %xmm7            # /6
    mulsd %xmm4, %xmm7            # *w3
    addsd %xmm7, %xmm6            # l in xmm6

    # apply flattening: r = flat*r + (1-flat)*s2, l = flat*l + (1-flat)*s2
    movapd %xmm15, %xmm7
    mulsd %xmm5, %xmm7            # flat*r
    movapd .Lone, %xmm8
    subsd %xmm15, %xmm8          # 1-flat
    movapd %xmm2, %xmm9
    mulsd %xmm8, %xmm9            # (1-flat)*s2
    addsd %xmm9, %xmm7            # new r

    movapd %xmm15, %xmm8
    mulsd %xmm6, %xmm8            # flat*l
    movapd .Lone, %xmm9
    subsd %xmm15, %xmm9
    movapd %xmm2, %xmm10
    mulsd %xmm9, %xmm10           # (1-flat)*s2
    addsd %xmm10, %xmm8           # new l

    # check (r-s2)*(s2-l) <= 0
    movapd %xmm7, %xmm10
    subsd %xmm2, %xmm10           # r-s2
    movapd %xmm2, %xmm11
    subsd %xmm8, %xmm11           # s2-l
    mulsd %xmm11, %xmm10          # product
    xorps %xmm11, %xmm11
    ucomisd %xmm11, %xmm10
    jbe .Lskip_override
    jmp .Lstore_states
.Lskip_override:
    movapd %xmm2, %xmm7
    movapd %xmm2, %xmm8
.Lstore_states:
    movsd %xmm7, 0(%r9)
    movsd %xmm8, 0(%r8)

    addq $8, %r8
    addq $8, %r9
    incq %r10
    cmpq $7, %r10
    jne .Lk_loop

    # Apply small density/pressure clamps
    movq %r11, %rax
    addq $1, %rax
    imulq $56, %rax, %rcx
    movq %rsi, %r8
    addq %rcx, %r8
    movq %rdi, %r9
    addq %rcx, %r9

    movsd 0(%r8), %xmm0
    movsd -16(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lskip_ldens
    movsd %xmm1, 0(%r8)
.Lskip_ldens:
    movsd 0(%r9), %xmm0
    movsd -16(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lskip_rdens
    movsd %xmm1, 0(%r9)
.Lskip_rdens:
    movsd 32(%r8), %xmm0
    movsd 16(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lskip_lpres
    movsd %xmm1, 32(%r8)
.Lskip_lpres:
    movsd 32(%r9), %xmm0
    movsd 16(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lskip_rpres
    movsd %xmm1, 32(%r9)
.Lskip_rpres:

    incq %r11
    cmpq %r15, %r11
    jle .Lstate_loop

    # ---------- Step 3: Riemann flux for faces 0..n ----------
    xorl %r14d, %r14d             # f
face_loop:
    movq %r14, %rax
    imulq $56, %rax, %rcx
    movq %rdi, %r8
    addq %rcx, %r8                # right[f-1]
    movq %rsi, %r9
    addq %rcx, %r9
    addq $56, %r9                 # left[f]

    # Check tiny
    movsd 0(%r8), %xmm0           # rho_L
    movsd 0(%r9), %xmm1           # rho_R
    movsd 32(%r8), %xmm2          # p_L
    movsd 32(%r9), %xmm3          # p_R
    movsd -8(%rbp), %xmm4         # tiny
    xorps %xmm5, %xmm5
    # Check each value: 0 < x < tiny
    movapd %xmm0, %xmm6
    ucomisd %xmm5, %xmm6
    jbe .Lcheck_next1
    ucomisd %xmm4, %xmm6
    jb .Lzero_flux
.Lcheck_next1:
    movapd %xmm1, %xmm6
    ucomisd %xmm5, %xmm6
    jbe .Lcheck_next2
    ucomisd %xmm4, %xmm6
    jb .Lzero_flux
.Lcheck_next2:
    movapd %xmm2, %xmm6
    ucomisd %xmm5, %xmm6
    jbe .Lcheck_next3
    ucomisd %xmm4, %xmm6
    jb .Lzero_flux
.Lcheck_next3:
    movapd %xmm3, %xmm6
    ucomisd %xmm5, %xmm6
    jbe .Lnot_tiny
    ucomisd %xmm4, %xmm6
    jb .Lzero_flux
    jmp .Lnot_tiny
.Lzero_flux:
    movq 32(%rbp), %rax
    movq %r14, %rcx
    imulq $5, %rcx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    xorps %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lnext_face

.Lnot_tiny:
    # Compute c_L, c_R
    movsd 40(%r8), %xmm6
    mulsd 32(%r8), %xmm6
    divsd 0(%r8), %xmm6
    sqrtsd %xmm6, %xmm6          # c_L

    movsd 40(%r9), %xmm7
    mulsd 32(%r9), %xmm7
    divsd 0(%r9), %xmm7
    sqrtsd %xmm7, %xmm7          # c_R

    # SL = min(u_L-c_L, u_R-c_R), SR = max(u_L+c_L, u_R+c_R)
    movsd 8(%r8), %xmm8
    subsd %xmm6, %xmm8           # u_L-c_L
    movsd 8(%r9), %xmm9
    subsd %xmm7, %xmm9           # u_R-c_R
    minsd %xmm9, %xmm8           # SL

    movsd 8(%r8), %xmm10
    addsd %xmm6, %xmm10          # u_L+c_L
    movsd 8(%r9), %xmm11
    addsd %xmm7, %xmm11          # u_R+c_R
    maxsd %xmm11, %xmm10         # SR

    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L
    movsd 8(%r8), %xmm12
    mulsd %xmm12, %xmm12         # u^2
    movsd 16(%r8), %xmm13
    mulsd %xmm13, %xmm13         # v^2
    addsd %xmm13, %xmm12
    movsd 24(%r8), %xmm13
    mulsd %xmm13, %xmm13         # w^2
    addsd %xmm13, %xmm12
    movsd .Lhalf, %xmm13
    mulsd %xmm13, %xmm12
    mulsd 0(%r8), %xmm12
    addsd 48(%r8), %xmm12        # E_L

    # E_R
    movsd 8(%r9), %xmm13
    mulsd %xmm13, %xmm13
    movsd 16(%r9), %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13
    movsd 24(%r9), %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13
    movsd .Lhalf, %xmm14
    mulsd %xmm14, %xmm13
    mulsd 0(%r9), %xmm13
    addsd 48(%r9), %xmm13        # E_R

    # Compute and store U_L, F_L, U_R, F_R
    # U_L: rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L
    movsd 0(%r8), %xmm14         # rho_L
    movsd 8(%r8), %xmm15         # u_L
    movapd %xmm14, %xmm0
    mulsd %xmm15, %xmm0          # rho*u
    movsd 16(%r8), %xmm1
    mulsd %xmm14, %xmm1          # rho*v
    movsd 24(%r8), %xmm2
    mulsd %xmm14, %xmm2          # rho*w

    # F_L: rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u
    movapd %xmm0, %xmm3          # F_L0 = rho*u
    movapd %xmm15, %xmm4
    mulsd %xmm4, %xmm4           # u^2
    mulsd %xmm14, %xmm4
    addsd 32(%r8), %xmm4         # F_L1
    movapd %xmm15, %xmm5
    mulsd 16(%r8), %xmm5
    mulsd %xmm14, %xmm5          # F_L2
    movapd %xmm15, %xmm6
    mulsd 24(%r8), %xmm6
    mulsd %xmm14, %xmm6          # F_L3
    movapd %xmm12, %xmm7
    addsd 32(%r8), %xmm7
    mulsd %xmm15, %xmm7          # F_L4

    movapd %xmm14, -160(%rbp)
    movapd %xmm0, -152(%rbp)
    movapd %xmm1, -144(%rbp)
    movapd %xmm2, -136(%rbp)
    movapd %xmm12, -128(%rbp)
    movapd %xmm3, -120(%rbp)
    movapd %xmm4, -112(%rbp)
    movapd %xmm5, -104(%rbp)
    movapd %xmm6, -96(%rbp)
    movapd %xmm7, -88(%rbp)

    # U_R, F_R
    movsd 0(%r9), %xmm14         # rho_R
    movsd 8(%r9), %xmm15         # u_R
    movapd %xmm14, %xmm0
    mulsd %xmm15, %xmm0
    movsd 16(%r9), %xmm1
    mulsd %xmm14, %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm14, %xmm2

    movapd %xmm0, %xmm3
    movapd %xmm15, %xmm4
    mulsd %xmm4, %xmm4
    mulsd %xmm14, %xmm4
    addsd 32(%r9), %xmm4
    movapd %xmm15, %xmm5
    mulsd 16(%r9), %xmm5
    mulsd %xmm14, %xmm5
    movapd %xmm15, %xmm6
    mulsd 24(%r9), %xmm6
    mulsd %xmm14, %xmm6
    movapd %xmm13, %xmm7
    addsd 32(%r9), %xmm7
    mulsd %xmm15, %xmm7

    movapd %xmm14, -80(%rbp)
    movapd %xmm0, -72(%rbp)
    movapd %xmm1, -64(%rbp)
    movapd %xmm2, -56(%rbp)
    movapd %xmm13, -48(%rbp)
    movapd %xmm3, -40(%rbp)
    movapd %xmm4, -32(%rbp)
    movapd %xmm5, -24(%rbp)
    movapd %xmm6, -16(%rbp)
    movapd %xmm7, -8(%rbp)

    # Check hybrid
    testl %r14d, %r14d
    jz .Lnon_hybrid

    # Check shock
    movq %r13, %rax
    movq %r14, %rcx
    movq (%rax,%rcx,8), %rdx     # shock[f]
    decq %rcx
    movq (%rax,%rcx,8), %rax     # shock[f-1]
    orq %rax, %rdx
    testq %rdx, %rdx
    jnz .Lhybrid_case

.Lnon_hybrid:
    # if SL >= 0 use F_L
    xorps %xmm0, %xmm0
    ucomisd %xmm8, %xmm0
    jbe .Luse_FL

    # else compute qs, ps
    # denominator = rho_R*(SR-u_R) - rho_L*(SL-u_L)
    movapd %xmm10, %xmm0
    subsd 8(%r9), %xmm0          # SR-u_R
    mulsd 0(%r9), %xmm0          # rho_R*(SR-u_R)
    movapd %xmm8, %xmm1
    subsd 8(%r8), %xmm1          # SL-u_L
    mulsd 0(%r8), %xmm1
    subsd %xmm1, %xmm0           # denom

    # numerator
    movsd 8(%r9), %xmm1
    mulsd 0(%r9), %xmm1          # rho_R*u_R
    movapd %xmm10, %xmm2
    subsd 8(%r9), %xmm2
    mulsd %xmm2, %xmm1           # rho_R*u_R*(SR-u_R)
    movsd 8(%r8), %xmm2
    mulsd 0(%r8), %xmm2          # rho_L*u_L
    movapd %xmm8, %xmm3
    subsd 8(%r8), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    addsd 32(%r8), %xmm1
    subsd 32(%r9), %xmm1
    divsd %xmm0, %xmm1           # qs

    # ps = rho_L*(SL-u_L)*(qs-u_L)+p_L
    movapd %xmm8, %xmm2
    subsd 8(%r8), %xmm2
    mulsd 0(%r8), %xmm2
    movapd %xmm1, %xmm3
    subsd 8(%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd 32(%r8), %xmm2         # ps

    # choose K
    xorps %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    jb .Lqs_neg
    movq %r8, %r10               # K = L
    movapd %xmm8, %xmm4          # S = SL
    jmp .Lhave_K
.Lqs_neg:
    xorps %xmm3, %xmm3
    ucomisd %xmm3, %xmm10
    jb .Luse_FR
    movq %r9, %r10               # K = R
    movapd %xmm10, %xmm4         # S = SR
    jmp .Lhave_K

.Luse_FL:
    movapd -120(%rbp), %xmm0
    movapd -112(%rbp), %xmm1
    movapd -104(%rbp), %xmm2
    movapd -96(%rbp), %xmm3
    movapd -88(%rbp), %xmm4
    jmp .Lstore_flux

.Luse_FR:
    movapd -40(%rbp), %xmm0
    movapd -32(%rbp), %xmm1
    movapd -24(%rbp), %xmm2
    movapd -16(%rbp), %xmm3
    movapd -8(%rbp), %xmm4
    jmp .Lstore_flux

.Lhave_K:
    # d = S - qs
    movapd %xmm4, %xmm5
    subsd %xmm1, %xmm5           # d

    # (S-u_K)/d
    movapd 8(%r10), %xmm6
    movapd %xmm4, %xmm7
    subsd %xmm6, %xmm7           # S-u_K
    divsd %xmm5, %xmm7           # (S-u_K)/d

    # Us0 = rho_K*(S-u_K)/d
    movapd %xmm7, %xmm8
    mulsd 0(%r10), %xmm8         # Us0

    # Us1 = Us0 * qs
    movapd %xmm8, %xmm9
    mulsd %xmm1, %xmm9           # Us1

    # Us2 = rho_K*v_K*(S-u_K)/d
    movapd %xmm7, %xmm10
    mulsd 16(%r10), %xmm10       # Us2

    # Us3 = rho_K*w_K*(S-u_K)/d
    movapd %xmm7, %xmm11
    mulsd 24(%r10), %xmm11       # Us3

    # Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d
    movapd %xmm7, %xmm12
    mulsd 48(%r10), %xmm12       # E_K*(S-u_K)/d
    movapd %xmm2, %xmm13
    mulsd %xmm1, %xmm13          # ps*qs
    movapd 32(%r10), %xmm14
    movapd 8(%r10), %xmm15
    mulsd %xmm15, %xmm14         # p_K*u_K
    subsd %xmm14, %xmm13
    divsd %xmm5, %xmm13
    addsd %xmm13, %xmm12         # Us4

    # Compute F = F_K + S*(Us - U_K)
    # F0
    cmpq %r8, %r10
    je .Lk_is_L
    movapd -40(%rbp), %xmm0      # F_R0
    jmp .Lcompute0
.Lk_is_L:
    movapd -120(%rbp), %xmm0     # F_L0
.Lcompute0:
    movapd %xmm8, %xmm1          # Us0
    subsd 0(%r10), %xmm1         # Us0 - U0
    mulsd %xmm4, %xmm1           # S*(Us0-U0)
    addsd %xmm1, %xmm0           # F0

    cmpq %r8, %r10
    je .Lk_is_L1
    movapd -32(%rbp), %xmm1
    jmp .Lcompute1
.Lk_is_L1:
    movapd -112(%rbp), %xmm1
.Lcompute1:
    movapd %xmm9, %xmm2
    subsd 8(%r10), %xmm2
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm1           # F1

    cmpq %r8, %r10
    je .Lk_is_L2
    movapd -24(%rbp), %xmm2
    jmp .Lcompute2
.Lk_is_L2:
    movapd -104(%rbp), %xmm2
.Lcompute2:
    movapd %xmm10, %xmm3
    subsd 16(%r10), %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2           # F2

    cmpq %r8, %r10
    je .Lk_is_L3
    movapd -16(%rbp), %xmm3
    jmp .Lcompute3
.Lk_is_L3:
    movapd -96(%rbp), %xmm3
.Lcompute3:
    movapd %xmm11, %xmm5
    subsd 24(%r10), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3           # F3

    cmpq %r8, %r10
    je .Lk_is_L4
    movapd -8(%rbp), %xmm4
    jmp .Lcompute4
.Lk_is_L4:
    movapd -88(%rbp), %xmm4
.Lcompute4:
    movapd %xmm12, %xmm5
    subsd 48(%r10), %xmm5
    movapd %xmm4, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4           # F4

    jmp .Lstore_flux

.Lhybrid_case:
    # if SL > 0 use F_L
    xorps %xmm0, %xmm0
    ucomisd %xmm8, %xmm0
    jb .Luse_FL_hybrid          # 0 < SL

    # if SR < 0 use F_R
    ucomisd %xmm0, %xmm10
    jb .Luse_FR_hybrid

    # HLL: F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L))/(SR-SL)
    movapd %xmm10, %xmm0        # SR
    movapd %xmm8, %xmm1        # SL
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2          # denom

    # F0
    movapd -120(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movapd -40(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movapd -80(%rbp), %xmm4
    subsd -160(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movapd %xmm3, %xmm5

    # F1
    movapd -112(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movapd -32(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movapd -72(%rbp), %xmm4
    subsd -152(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movapd %xmm3, %xmm6

    # F2
    movapd -104(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movapd -24(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movapd -64(%rbp), %xmm4
    subsd -144(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movapd %xmm3, %xmm7

    # F3
    movapd -96(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movapd -16(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movapd -56(%rbp), %xmm4
    subsd -136(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movapd %xmm3, %xmm8

    # F4
    movapd -88(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movapd -8(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movapd -48(%rbp), %xmm4
    subsd -128(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movapd %xmm3, %xmm9

    movapd %xmm5, %xmm0
    movapd %xmm6, %xmm1
    movapd %xmm7, %xmm2
    movapd %xmm8, %xmm3
    movapd %xmm9, %xmm4
    jmp .Lstore_flux

.Luse_FL_hybrid:
    movapd -120(%rbp), %xmm0
    movapd -112(%rbp), %xmm1
    movapd -104(%rbp), %xmm2
    movapd -96(%rbp), %xmm3
    movapd -88(%rbp), %xmm4
    jmp .Lstore_flux

.Luse_FR_hybrid:
    movapd -40(%rbp), %xmm0
    movapd -32(%rbp), %xmm1
    movapd -24(%rbp), %xmm2
    movapd -16(%rbp), %xmm3
    movapd -8(%rbp), %xmm4

.Lstore_flux:
    movq 32(%rbp), %rax
    movq %r14, %rcx
    imulq $5, %rcx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd %xmm0, 0(%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm3, 24(%rax)
    movsd %xmm4, 32(%rax)

.Lnext_face:
    incq %r14
    cmpq %r15, %r14
    jle .Lface_loop

    # ---------- Step 4: artificial viscosity ----------
    xorl %r14d, %r14d
visc_loop:
    # A = cell f-1, B = cell f
    # q_A = q + 7*(f+3), q_B = q + 7*(f+4)
    movq %r14, %rax
    addq $3, %rax
    imulq $7, %rax, %rax
    addq %r12, %rax              # q_A
    movq %rax, %r8

    movq %r14, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    addq %r12, %rax              # q_B
    movq %rax, %r9

    # nu = cvisc * max(-(u_B - u_A), 0)
    movsd 8(%r9), %xmm0          # u_B
    subsd 8(%r8), %xmm0          # u_B-u_A
    xorps %xmm1, %xmm1
    subsd %xmm0, %xmm1           # -(u_B-u_A)
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm1           # max(...,0)
    movsd 24(%rbp), %xmm0        # cvisc
    mulsd %xmm0, %xmm1           # nu

    # C_A: rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, 0.5*rho_A*(u^2+v^2+w^2)+re_A
    movsd 0(%r8), %xmm2          # rho_A
    movsd 8(%r8), %xmm3          # u_A
    movsd 16(%r8), %xmm4         # v_A
    movsd 24(%r8), %xmm5         # w_A

    # C_A0 = rho_A, C_B0 = rho_B
    movsd 0(%r9), %xmm6          # rho_B
    # diff0 = C_A0 - C_B0
    movapd %xmm2, %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7          # nu*(C_A0-C_B0)

    movq 32(%rbp), %rax
    movq %r14, %rcx
    imulq $5, %rcx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 0(%rax), %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, 0(%rax)

    # C_A1 = rho_A*u_A, C_B1 = rho_B*u_B
    movapd %xmm2, %xmm7
    mulsd %xmm3, %xmm7          # rho_A*u_A
    movapd %xmm6, %xmm8
    mulsd 8(%r9), %xmm8         # rho_B*u_B
    subsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    movsd 8(%rax), %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, 8(%rax)

    # C_A2 = rho_A*v_A, C_B2 = rho_B*v_B
    movapd %xmm2, %xmm7
    mulsd %xmm4, %xmm7
    movapd %xmm6, %xmm8
    mulsd 16(%r9), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    movsd 16(%rax), %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, 16(%rax)

    # C_A3 = rho_A*w_A, C_B3 = rho_B*w_B
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movapd %xmm6, %xmm8
    mulsd 24(%r9), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    movsd 24(%rax), %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, 24(%rax)

    # C_A4 = 0.5*rho_A*(u_A^2+v_A^2+w_A^2)+re_A
    movapd %xmm3, %xmm7
    mulsd %xmm7, %xmm7          # u_A^2
    movapd %xmm4, %xmm8
    mulsd %xmm8, %xmm8          # v_A^2
    addsd %xmm8, %xmm7
    movapd %xmm5, %xmm8
    mulsd %xmm8, %xmm8          # w_A^2
    addsd %xmm8, %xmm7
    movsd .Lhalf, %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm2, %xmm7
    addsd 48(%r8), %xmm7        # C_A4

    # C_B4
    movsd 8(%r9), %xmm8
    mulsd %xmm8, %xmm8
    movsd 16(%r9), %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd 24(%r9), %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd .Lhalf, %xmm9
    mulsd %xmm9, %xmm8
    mulsd %xmm6, %xmm8
    addsd 48(%r9), %xmm8        # C_B4

    subsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    movsd 32(%rax), %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, 32(%rax)

    incq %r14
    cmpq %r15, %r14
    jle .Lvisc_loop

    leave
    ret

.section .rodata
.Lone: .double 1.0
.Lp85: .double 0.85
.Lp75: .double 0.75
.Lp10: .double 0.10
.Lp50: .double 0.50
.Lp1: .double 0.1
.Lp3: .double 0.3
.Lp6: .double 0.6
.L13_12: .double 1.0833333333333333
.L1_4: .double 0.25
.L1e36: .double 1e-36
.Labsmask: .quad 0x7fffffffffffffff, 0
.Ltiny2: .double 1e-99
.Lhalf: .double 0.5
.Lone6: .double 0.16666666666666666
.L7: .double 7.0
.L11: .double 11.0
.L5: .double 5.0
.size spark_faceflux, .-spark_faceflux
