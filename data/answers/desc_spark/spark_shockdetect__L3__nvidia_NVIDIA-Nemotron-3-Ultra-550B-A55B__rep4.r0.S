.section .rodata
.align 16
const_minus_0_2:
    .double -0.2, -0.2
const_abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    push %r12
    mov %rdx, %r12            # shock pointer (4th argument)
    sub $8, %rsp
    movsd %xmm0, (%rsp)       # store tiny for scalar fallback

    # Load constants
    movapd const_minus_0_2(%rip), %xmm1   # -0.2 vector
    movapd const_abs_mask(%rip), %xmm2    # absolute value mask
    movapd %xmm0, %xmm15
    shufpd $0, %xmm15, %xmm15            # tiny vector [tiny, tiny]

    xor %r10, %r10        # i = 0
    mov %rsi, %r9         # base_ptr = q (points to cell -1)

.Lloop:
    cmp %rdi, %r10
    jge .Ldone

    lea 1(%r10), %r11
    cmp %rdi, %r11
    jl .Ltwo

    # Scalar fallback for last cell
    jmp .Lscalar

.Ltwo:
    # Load 4 cells: i-1, i, i+1, i+2 from base_ptr %r9 (unaligned loads)
    movupd (%r9), %xmm0           # cell i-1: rho0, u0
    movupd 32(%r9), %xmm3         # cell i-1: p0, gamma0
    movupd 56(%r9), %xmm4         # cell i:   rho1, u1
    movupd 88(%r9), %xmm5         # cell i:   p1, gamma1
    movupd 112(%r9), %xmm6        # cell i+1: rho2, u2
    movupd 144(%r9), %xmm7        # cell i+1: p2, gamma2
    movupd 168(%r9), %xmm8        # cell i+2: rho3, u3
    movupd 200(%r9), %xmm9        # cell i+2: p3, gamma3

    # Separate fields into vectors of two
    # rho01, u01
    movapd %xmm0, %xmm10
    unpcklpd %xmm4, %xmm10        # %xmm10 = rho01
    movapd %xmm0, %xmm11
    unpckhpd %xmm4, %xmm11        # %xmm11 = u01

    # p01, gamma01
    movapd %xmm3, %xmm12
    unpcklpd %xmm5, %xmm12        # %xmm12 = p01
    movapd %xmm3, %xmm13
    unpckhpd %xmm5, %xmm13        # %xmm13 = gamma01

    # rho23, u23
    movapd %xmm6, %xmm14
    unpcklpd %xmm8, %xmm14        # %xmm14 = rho23
    movapd %xmm6, %xmm0
    unpckhpd %xmm8, %xmm0         # %xmm0 = u23

    # p23, gamma23
    movapd %xmm7, %xmm3
    unpcklpd %xmm9, %xmm3         # %xmm3 = p23
    movapd %xmm7, %xmm4
    unpckhpd %xmm9, %xmm4         # %xmm4 = gamma23

    # Now:
    # %xmm10 = rho01, %xmm14 = rho23
    # %xmm11 = u01,   %xmm0  = u23
    # %xmm12 = p01,   %xmm3  = p23
    # %xmm13 = gamma01, %xmm4 = gamma23
    # %xmm15 = tiny_vec, %xmm1 = -0.2_vec, %xmm2 = abs_mask

    # Compute cs01 = sqrt(gamma01 * p01 / max(rho01, tiny))
    maxpd %xmm15, %xmm10
    mulpd %xmm12, %xmm13
    divpd %xmm10, %xmm13
    sqrtpd %xmm13, %xmm13         # cs01 in %xmm13

    # Compute cs23 = sqrt(gamma23 * p23 / max(rho23, tiny))
    maxpd %xmm15, %xmm14
    mulpd %xmm3, %xmm4
    divpd %xmm14, %xmm4
    sqrtpd %xmm4, %xmm4           # cs23 in %xmm4

    # p12, u12, cs12 (middle values for the two cells)
    movapd %xmm12, %xmm14
    shufpd $1, %xmm3, %xmm14      # %xmm14 = p12 = [p1, p2]
    movapd %xmm11, %xmm5
    shufpd $1, %xmm0, %xmm5       # %xmm5 = u12 = [u1, u2]
    movapd %xmm13, %xmm6
    shufpd $1, %xmm4, %xmm6       # %xmm6 = cs12 = [cs1, cs2]

    # Condition 1: |p_ip1 - p_im1| >= min(p_im1, p_i, p_ip1)
    movapd %xmm3, %xmm7
    subpd %xmm12, %xmm7           # %xmm7 = [p2-p0, p3-p1]
    andpd %xmm2, %xmm7            # absolute difference

    minpd %xmm3, %xmm14           # %xmm14 = min(p12, p23)
    minpd %xmm14, %xmm12          # %xmm12 = min(p01, %xmm14) = min_p

    cmppd $5, %xmm12, %xmm7       # %xmm7 = cond1 mask (nlt = >=)

    # Condition 2: (u_ip1 - u_im1) <= -0.2 * min(cs_im1, cs_i, cs_ip1)
    movapd %xmm0, %xmm8
    subpd %xmm11, %xmm8           # %xmm8 = [u2-u0, u3-u1]

    minpd %xmm4, %xmm6            # %xmm6 = min(cs12, cs23)
    minpd %xmm6, %xmm13           # %xmm13 = min(cs01, %xmm6) = min_cs

    movapd %xmm13, %xmm9
    mulpd %xmm1, %xmm9            # %xmm9 = -0.2 * min_cs

    cmppd $2, %xmm9, %xmm8        # %xmm8 = cond2 mask (le = <=)

    # Combine conditions
    andpd %xmm8, %xmm7            # %xmm7 = both true

    # Store results as long (1 or 0)
    movmskpd %xmm7, %eax
    xor %rcx, %rcx
    test $1, %al
    setne %cl
    mov %rcx, (%r12,%r10,8)
    shr $1, %eax
    xor %rcx, %rcx
    test $1, %al
    setne %cl
    mov %rcx, 8(%r12,%r10,8)

    add $2, %r10
    add $112, %r9
    jmp .Lloop

.Lscalar:
    # r10 = i, r9 = base of cell i-1
    # Load three cells: i-1, i, i+1
    movsd (%r9), %xmm0            # rho_im1
    movsd 8(%r9), %xmm3           # u_im1
    movsd 32(%r9), %xmm4          # p_im1
    movsd 40(%r9), %xmm5          # gamma_im1

    movsd 56(%r9), %xmm6          # rho_i
    movsd 64(%r9), %xmm7          # u_i
    movsd 88(%r9), %xmm8          # p_i
    movsd 96(%r9), %xmm9          # gamma_i

    movsd 112(%r9), %xmm10        # rho_ip1
    movsd 120(%r9), %xmm11        # u_ip1
    movsd 144(%r9), %xmm12        # p_ip1
    movsd 152(%r9), %xmm13        # gamma_ip1

    movsd (%rsp), %xmm14          # tiny

    # cs_im1
    maxsd %xmm14, %xmm0
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm5           # cs_im1 in %xmm5

    # cs_i
    maxsd %xmm14, %xmm6
    mulsd %xmm8, %xmm9
    divsd %xmm6, %xmm9
    sqrtsd %xmm9, %xmm9           # cs_i in %xmm9

    # cs_ip1
    maxsd %xmm14, %xmm10
    mulsd %xmm12, %xmm13
    divsd %xmm10, %xmm13
    sqrtsd %xmm13, %xmm13         # cs_ip1 in %xmm13

    # Condition 1
    subsd %xmm4, %xmm12           # p_ip1 - p_im1
    andpd %xmm2, %xmm12           # absolute difference

    minsd %xmm12, %xmm8           # min(p_i, p_ip1)
    minsd %xmm8, %xmm4            # min(p_im1, min_p)

    cmppd $5, %xmm4, %xmm12       # cond1 mask in %xmm12

    # Condition 2
    subsd %xmm3, %xmm11           # u_ip1 - u_im1

    minsd %xmm13, %xmm9           # min(cs_i, cs_ip1)
    minsd %xmm9, %xmm5            # min(cs_im1, min_cs)

    mulsd %xmm1, %xmm5            # -0.2 * min_cs

    cmppd $2, %xmm5, %xmm11       # cond2 mask in %xmm11

    andpd %xmm11, %xmm12          # both

    movmskpd %xmm12, %eax
    and $1, %eax
    mov %rax, (%r12,%r10,8)

.Ldone:
    add $8, %rsp
    pop %r12
    ret
