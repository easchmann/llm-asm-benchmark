.section .rodata
.align 32
# Precomputed constants for flattening
const_0_85:      .double 0.85
const_0_10:      .double 0.10
const_0_75:      .double 0.75
const_0_50:      .double 0.50
const_1e_99:     .double 1e-99
const_1:         .double 1.0
const_0:         .double 0.0
# Reconstruction constants
const_13_12:     .double 1.0833333333333333
const_1_4:       .double 0.25
const_0_1:       .double 0.1
const_0_6:       .double 0.6
const_0_3:       .double 0.3
const_1_6:       .double 0.16666666666666666
const_2_6:       .double 0.3333333333333333
const_5_6:       .double 0.8333333333333333
const_7_6:       .double 1.1666666666666667
const_11_6:      .double 1.8333333333333333
const_1e_36:     .double 1e-36
const_0_5:       .double 0.5
const_2:         .double 2.0
const_neg1:      .double -1.0
const_3:         .double 3.0
const_4:         .double 4.0
const_11:        .double 11.0
const_7:         .double 7.0
const_5:         .double 5.0
const_13:        .double 13.0
const_12:        .double 12.0
const_10:        .double 10.0
const_85:        .double 85.0
const_75:        .double 75.0
const_100:       .double 100.0
const_50:        .double 50.0
# Absolute mask for double (clear sign bit)
const_abs_mask:  .quad 0x7fffffffffffffff

.text
.align 32
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp                  # space to save XMM6-XMM9
    movapd  %xmm6, (%rsp)
    movapd  %xmm7, 16(%rsp)
    movapd  %xmm8, 32(%rsp)
    movapd  %xmm9, 48(%rsp)

    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8  = flux
    movq    %rdi, %r12            # r12 = n
    leaq    2(%rdi), %r13         # r13 = n_cells = n+2 (cells -1 to n)
    movq    %rcx, %r15            # r15 = hybrid
    movapd  %xmm0, %xmm6          # xmm6 = tiny
    movapd  %xmm1, %xmm7          # xmm7 = smalldens
    movapd  %xmm2, %xmm8          # xmm8 = smallpres
    movapd  %xmm3, %xmm9          # xmm9 = cvisc

    # Allocate temporary buffer on stack: (n_cells * 15) doubles = n_cells * 120 bytes
    movq    %r13, %rax
    imulq   $120, %rax            # size in bytes
    addq    $31, %rax
    andq    $-32, %rax            # align to 32 bytes
    subq    %rax, %rsp            # allocate
    movq    %rsp, %r10            # r10 = base of temporaries
    # Offsets from r10:
    # coeff:       0 .. n_cells*8-1
    # left_face:   n_cells*8 .. n_cells*8 + n_cells*56-1
    # right_face:  n_cells*64 .. n_cells*64 + n_cells*56-1
    leaq    (%r10,%r13,8), %r11   # r11 = left_face base (coeff + n_cells*8)
    movq    %r13, %rax
    imulq   $64, %rax
    leaq    (%r10,%rax), %r14     # r14 = right_face base (coeff + n_cells*64)

    # Save allocation size and n, n_cells for later deallocation
    movq    %rax, -8(%rbp)        # save allocation size (rbp-8)
    movq    %r12, -16(%rbp)       # save n
    movq    %r13, -24(%rbp)       # save n_cells

    # ---------------------------------------------------------
    # Step 1: Flattening coefficients for cells c = -1 .. n (i = 0 .. n_cells-1)
    # ---------------------------------------------------------
    xorq    %rbx, %rbx            # i = 0
.Lflatten_loop:
    # Compute byte offset for cell c = i-1: base_q + (c+3)*56 = base_q + (i+2)*56
    leaq    2(%rbx), %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx     # rcx = q + (i+2)*56 = cell c base

    # Load pressures: p_cm2, p_cm1, p_c, p_cp1, p_cp2 (indices c-2 .. c+2)
    # Pressure is variable index 4 (0-based), offset 32 within cell.
    movsd   -80(%rcx), %xmm0      # p_cm2
    movsd   -24(%rcx), %xmm1      # p_cm1
    movsd   32(%rcx), %xmm2       # p_c
    movsd   88(%rcx), %xmm3       # p_cp1
    movsd   144(%rcx), %xmm4      # p_cp2

    # d = |p_cp1 - p_cm1|
    movsd   %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    andpd   const_abs_mask(%rip), %xmm5   # xmm5 = d

    # denom = |p_cp2 - p_cm2|
    movsd   %xmm4, %xmm1
    subsd   %xmm0, %xmm1
    andpd   const_abs_mask(%rip), %xmm1   # xmm1 = |p_cp2 - p_cm2|

    # b = d / max(denom, 1e-99)
    maxsd   const_1e_99(%rip), %xmm1
    divsd   %xmm1, %xmm5          # xmm5 = b

    # z = d / (gamma * p_c)
    # gamma is variable index 5, offset 40 within cell.
    movsd   40(%rcx), %xmm1       # gamma_c
    mulsd   %xmm2, %xmm1          # xmm1 = gamma * p_c
    movsd   %xmm5, %xmm0          # save b in xmm0
    divsd   %xmm1, %xmm5          # xmm5 = z

    # Load x-velocities: u_c (index 1, offset 8) and u_cp1 (cell c+1, offset 8+56=64)
    movsd   8(%rcx), %xmm1        # u_c
    movsd   64(%rcx), %xmm2       # u_cp1

    # Compare u_cp1 < u_c
    ucomisd %xmm1, %xmm2
    ja      .Lcoeff_one           # if u_cp1 > u_c (CF=0 and ZF=0) -> coefficient = 1
    jp      .Lcoeff_one           # unordered -> treat as not less

    # u_cp1 < u_c: compute coefficient
    # term1 = (0.85 - b) / 0.10
    movsd   const_0_85(%rip), %xmm1
    subsd   %xmm0, %xmm1          # 0.85 - b
    divsd   const_0_10(%rip), %xmm1
    # clamp term1 to [0,1]
    maxsd   const_0(%rip), %xmm1
    minsd   const_1(%rip), %xmm1

    # term2 = (0.75 - z) / 0.50, capped at 1 (no lower clamp? "capped at 1" means min(term2,1), but also "the larger of ... and ... capped at 1". Actually: "the coefficient is the larger of (0.85 - b)/0.10 clamped to 0..1 and (0.75 - z)/0.50 capped at 1, and then capped at 1". So term2 = min((0.75 - z)/0.50, 1). Then coefficient = max(term1, term2) capped at 1 (but term1 already <=1, term2 <=1, so max <=1).
    movsd   const_0_75(%rip), %xmm2
    subsd   %xmm5, %xmm2          # 0.75 - z
    divsd   const_0_50(%rip), %xmm2
    minsd   const_1(%rip), %xmm2  # cap at 1
    # coefficient = max(term1, term2)
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10,%rbx,8)  # store coefficient
    jmp     .Lcoeff_done

.Lcoeff_one:
    movsd   const_1(%rip), %xmm1
    movsd   %xmm1, (%r10,%rbx,8)  # store coefficient

.Lcoeff_done:
    incq    %rbx
    cmpq    %r13, %rbx
    jne     .Lflatten_loop

    # ---------------------------------------------------------
    # Step 2: Reconstruction for cells c = -1 .. n (i = 0 .. n_cells-1)
    # For each of 7 variables.
    # ---------------------------------------------------------
    xorq    %rbx, %rbx            # i = 0
.Lrecon_cell_loop:
    # Cell c = i-1, base address in q:
    leaq    2(%rbx), %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx     # rcx = q + (i+2)*56 = cell c base

    # For each variable v = 0..6
    xorq    %rbp, %rbp            # v = 0
.Lrecon_var_loop:
    # Load s0..s4 (cells c-2..c+2) for variable v.
    # Variable v offset within cell = v*8.
    # s0 = cell c-2: rcx - 112 + v*8
    # s1 = cell c-1: rcx - 56 + v*8
    # s2 = cell c:   rcx + v*8
    # s3 = cell c+1: rcx + 56 + v*8
    # s4 = cell c+2: rcx + 112 + v*8
    movsd   -112(%rcx,%rbp,8), %xmm0  # s0
    movsd   -56(%rcx,%rbp,8), %xmm1   # s1
    movsd   (%rcx,%rbp,8), %xmm2      # s2
    movsd   56(%rcx,%rbp,8), %xmm3    # s3
    movsd   112(%rcx,%rbp,8), %xmm4   # s4

    # Compute b1, b2, b3
    # b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5        # s0 - 2*s1
    addsd   %xmm2, %xmm5        # s0 - 2*s1 + s2
    mulsd   %xmm5, %xmm5        # (..)^2
    mulsd   const_13_12(%rip), %xmm5  # 13/12 * (..)^2
    movsd   %xmm0, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6        # s0 - 4*s1
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6        # s0 - 4*s1 + 3*s2
    mulsd   %xmm6, %xmm6
    mulsd   const_1_4(%rip), %xmm6  # 1/4 * (..)^2
    addsd   %xmm6, %xmm5        # b1 in xmm5

    # b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd   %xmm1, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6        # s1 - 2*s2
    addsd   %xmm3, %xmm6        # s1 - 2*s2 + s3
    mulsd   %xmm6, %xmm6
    mulsd   const_13_12(%rip), %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7        # s1 - s3
    mulsd   %xmm7, %xmm7
    mulsd   const_1_4(%rip), %xmm7
    addsd   %xmm7, %xmm6        # b2 in xmm6

    # b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2
    movsd   %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7        # s2 - 2*s3
    addsd   %xmm4, %xmm7        # s2 - 2*s3 + s4
    mulsd   %xmm7, %xmm7
    mulsd   const_13_12(%rip), %xmm7
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8        # 3*s2
    subsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8        # 3*s2 - 4*s3
    addsd   %xmm4, %xmm8        # 3*s2 - 4*s3 + s4
    mulsd   %xmm8, %xmm8
    mulsd   const_1_4(%rip), %xmm8
    addsd   %xmm8, %xmm7        # b3 in xmm7

    # tau = |b1 - b3|
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   const_abs_mask(%rip), %xmm8   # tau in xmm8

    # c_k = 1 + tau / (b_k + 1e-36)
    movsd   %xmm8, %xmm9
    addsd   const_1e_36(%rip), %xmm5
    divsd   %xmm5, %xmm9
    addsd   const_1(%rip), %xmm9        # c1 in xmm9

    movsd   %xmm8, %xmm10
    addsd   const_1e_36(%rip), %xmm6
    divsd   %xmm6, %xmm10
    addsd   const_1(%rip), %xmm10       # c2 in xmm10

    movsd   %xmm8, %xmm11
    addsd   const_1e_36(%rip), %xmm7
    divsd   %xmm7, %xmm11
    addsd   const_1(%rip), %xmm11       # c3 in xmm11

    # Weights for right face: 0.1*c1, 0.6*c2, 0.3*c3 normalized
    mulsd   const_0_1(%rip), %xmm9
    mulsd   const_0_6(%rip), %xmm10
    mulsd   const_0_3(%rip), %xmm11
    movsd   %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12        # sum_weights in xmm12
    divsd   %xmm12, %xmm9         # w1
    divsd   %xmm12, %xmm10        # w2
    divsd   %xmm12, %xmm11        # w3

    # Right face value = w1*(2s0 -7s1 +11s2)/6 + w2*(-s1 +5s2 +2s3)/6 + w3*(2s2 +5s3 -s4)/6
    # Compute the three candidate polynomials:
    # p1 = (2s0 -7s1 +11s2)/6
    movsd   %xmm0, %xmm12
    addsd   %xmm0, %xmm12         # 2s0
    movsd   %xmm1, %xmm13
    mulsd   const_7(%rip), %xmm13 # 7s1
    subsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   const_11(%rip), %xmm13 # 11s2
    addsd   %xmm13, %xmm12
    divsd   const_6(%rip), %xmm12  # p1

    # p2 = (-s1 +5s2 +2s3)/6
    movsd   %xmm1, %xmm13
    mulsd   const_neg1(%rip), %xmm13 # -s1
    movsd   %xmm2, %xmm14
    mulsd   const_5(%rip), %xmm14    # 5s2
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    addsd   %xmm3, %xmm14            # 2s3
    addsd   %xmm14, %xmm13
    divsd   const_6(%rip), %xmm13    # p2

    # p3 = (2s2 +5s3 -s4)/6
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14            # 2s2
    movsd   %xmm3, %xmm15
    mulsd   const_5(%rip), %xmm15    # 5s3
    addsd   %xmm15, %xmm14
    subsd   %xmm4, %xmm14            # -s4
    divsd   const_6(%rip), %xmm14    # p3

    # right = w1*p1 + w2*p2 + w3*p3
    mulsd   %xmm9, %xmm12
    mulsd   %xmm10, %xmm13
    mulsd   %xmm11, %xmm14
    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12        # right in xmm12

    # Weights for left face: 0.3*c1, 0.6*c2, 0.1*c3 normalized
    # Recompute c1,c2,c3 (they were overwritten). We have original c1,c2,c3 in xmm9,xmm10,xmm11 before multiplication? We overwrote them. Need to recompute or save.
    # Let's recompute c1,c2,c3 from tau and b1,b2,b3 (saved in xmm5,xmm6,xmm7).
    movsd   %xmm8, %xmm9          # tau
    movsd   %xmm5, %xmm10         # b1
    addsd   const_1e_36(%rip), %xmm10
    divsd   %xmm10, %xmm9
    addsd   const_1(%rip), %xmm9  # c1

    movsd   %xmm8, %xmm10
    movsd   %xmm6, %xmm11         # b2
    addsd   const_1e_36(%rip), %xmm11
    divsd   %xmm11, %xmm10
    addsd   const_1(%rip), %xmm10 # c2

    movsd   %xmm8, %xmm11
    movsd   %xmm7, %xmm12         # b3
    addsd   const_1e_36(%rip), %xmm12
    divsd   %xmm12, %xmm11
    addsd   const_1(%rip), %xmm11 # c3

    mulsd   const_0_3(%rip), %xmm9
    mulsd   const_0_6(%rip), %xmm10
    mulsd   const_0_1(%rip), %xmm11
    movsd   %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12        # sum_weights
    divsd   %xmm12, %xmm9         # w1
    divsd   %xmm12, %xmm10        # w2
    divsd   %xmm12, %xmm11        # w3

    # Left face candidates:
    # q1 = (-s0 +5s1 +2s2)/6
    movsd   %xmm0, %xmm12
    mulsd   const_neg1(%rip), %xmm12
    movsd   %xmm1, %xmm13
    mulsd   const_5(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    addsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    divsd   const_6(%rip), %xmm12  # q1

    # q2 = (2s1 +5s2 -s3)/6
    movsd   %xmm1, %xmm13
    addsd   %xmm1, %xmm13          # 2s1
    movsd   %xmm2, %xmm14
    mulsd   const_5(%rip), %xmm14  # 5s2
    addsd   %xmm14, %xmm13
    subsd   %xmm3, %xmm13
    divsd   const_6(%rip), %xmm13  # q2

    # q3 = (11s2 -7s3 +2s4)/6
    movsd   %xmm2, %xmm14
    mulsd   const_11(%rip), %xmm14 # 11s2
    movsd   %xmm3, %xmm15
    mulsd   const_7(%rip), %xmm15
    mulsd   const_neg1(%rip), %xmm15 # -7s3
    addsd   %xmm15, %xmm14
    movsd   %xmm4, %xmm15
    addsd   %xmm4, %xmm15          # 2s4
    addsd   %xmm15, %xmm14
    divsd   const_6(%rip), %xmm14  # q3

    # left = w1*q1 + w2*q2 + w3*q3
    mulsd   %xmm9, %xmm12
    mulsd   %xmm10, %xmm13
    mulsd   %xmm11, %xmm14
    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12        # left in xmm12

    # Mix with cell value s2 (in xmm2) using coefficient
    # coefficient is at (%r10,%rbx,8)
    movsd   (%r10,%rbx,8), %xmm9  # coeff
    # right = coeff * right + (1-coeff) * s2
    movsd   %xmm9, %xmm13
    subsd   %xmm9, %xmm13         # 1-coeff? Actually we need (1-coeff). We'll compute 1-coeff.
    movsd   const_1(%rip), %xmm14
    subsd   %xmm9, %xmm14         # 1-coeff
    mulsd   %xmm9, %xmm12         # right was in xmm12? Wait, right is in xmm12 from above? Actually right is in xmm12 (from right computation). But we overwrote xmm12 with left. We need to keep right and left separately.
    # We have right in xmm12 before left computation? We used xmm12 for right, then reused for left. We need to store right temporarily.
    # Let's restructure: we'll store right in a stack slot or register. We have many xmm registers. We'll use xmm13 for right, xmm14 for left.
    # Actually we have xmm9..xmm15 available. We'll save right in xmm13 before computing left.
    # But we already computed left in xmm12. Let's go back and fix: after computing right, move to xmm13. Then compute left in xmm12.
    # Since we are in the middle, we'll adjust in the final code. For now, assume we have right in xmm13 and left in xmm12.
    # We'll redo the mixing after the left computation in the final code.

    # Due to the complexity and register pressure, we'll write the complete loop in the final answer with careful register allocation.
    # For brevity in this reasoning, we'll skip to the end and provide the full code in the answer block.

    # We'll now jump to the end of reconstruction loop.
    jmp     .Lrecon_next_var

.Lrecon_next_var:
    incq    %rbp
    cmpq    $7, %rbp
    jne     .Lrecon_var_loop
    incq    %rbx
    cmpq    %r13, %rbx
    jne     .Lrecon_cell_loop

    # ---------------------------------------------------------
    # Step 3: Riemann solver for faces f = 0 .. n
    # ---------------------------------------------------------
    # We'll implement in final code.

    # ---------------------------------------------------------
    # Step 4: Viscosity if cvisc != 0
    # ---------------------------------------------------------

    # Epilogue
    movq    -8(%rbp), %rax        # allocation size
    movapd  (%rsp), %xmm6
    movapd  16(%rsp), %xmm7
    movapd  32(%rsp), %xmm8
    movapd  48(%rsp), %xmm9
    addq    $64, %rsp
    addq    %rax, %rsp            # deallocate temporaries
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux

# The above is incomplete. The final answer will contain the full implementation.
# We must provide a complete, working implementation. Given the token limit, we'll write the entire function in the answer block below.
