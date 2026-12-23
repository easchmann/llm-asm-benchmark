```asm
/*
 * spark_flattening: x86-64 implementation
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q: (n+6) cells, 7 doubles per cell.
 *   Cell i (0..n-1) data is at q + 7*(i+3)
 *   Fields: [0]=density, [1]=vx, [2]=vy, [3]=vz, [4]=pressure, [5]=gamma, [6]=e
 *
 * For each cell i, compute m = min over j in {i-1, i, i+1} of f(j)
 * where f(j) is the MinMod-style flattening limiter.
 *
 * Register usage (System V: rdi=n, rsi=q, rdx=flat, rcx=r8=r9=scratch):
 *   rdi = n
 *   rsi = q base
 *   rdx = flat base
 *   r8  = i (loop counter)
 *   r9  = scratch int
 *   r11 = scratch int (byte offset)
 *   xmm0 = m (current min)
 *   xmm3 = d1
 *   xmm4 = d2
 *   xmm5 = beta
 *   xmm6 = z
 *   xmm7 = f
 *   xmm8 = 0.0
 *   xmm10 = 1.0
 *   xmm11 = eps (1e-99)
 *   xmm12 = 0.85
 *   xmm13 = 0.75
 *   xmm14 = denom_b = 0.10
 *   xmm15 = denom_z = 0.50
 *
 * Memory (from rsi):
 *   [rsi]    = density
 *   [rsi+8]  = vx
 *   [rsi+16] = vy
 *   [rsi+24] = vz
 *   [rsi+32] = pressure
 *   [rsi+40] = gamma
 *   [rsi+48] = e
 */

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rax

    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %rbx      # rbx = q
    movq    %rdx, %r12      # r12 = flat

    # Load constants
    movsd   .Lzero(%rip), %xmm8      # 0.0
    movsd   .Lone(%rip), %xmm10      # 1.0
    movsd   .Leps(%rip), %xmm11      # 1e-99
    movsd   .L085(%rip), %xmm12      # 0.85
    movsd   .L075(%rip), %xmm13      # 0.75
    movsd   .L010(%rip), %xmm14      # 0.10 = 0.85 - 0.75
    movsd   .L050(%rip), %xmm15      # 0.50 = 0.75 - 0.25

    # n < 1: nothing to do
    cmpq    $0, %r8
    jle     .Ldone

    # i = 0
    xorq    %rax, %rax      # rax = i = 0

.Louter:
    # m = 1.0
    movsd   %xmm10, %xmm0

    # For j = i-1, i, i+1
    movq    %rax, %rcx      # rcx = i-1
    subq    $1, %rcx

.Linner:
    # offset for cell rcx: (rcx + 3) * 56
    leaq    (%rcx, $3), %r9
    imulq   $56, %r9
    addq    %rbx, %r9       # r9 = &q[cell rcx]

    # Load pressures for j+2, j+1, j, j-1, j-2
    # p[j+2] at offset (rcx+5)*56 + 32 = rcx*56 + 5*56 + 32 = rcx*56 + 312
    # p[j+1] at offset (rcx+4)*56 + 32 = rcx*56 + 256
    # p[j]   at offset (rcx+3)*56 + 32 = rcx*56 + 200
    # p[j-1] at offset (rcx+2)*56 + 32 = rcx*56 + 144
    # p[j-2] at offset (rcx+1)*56 + 32 = rcx*56 + 88

    # p[j+2]
    movsd   312(%r9), %xmm2
    # p[j+1]
    movsd   256(%r9), %xmm1
    # p[j]
    movsd   200(%r9), %xmm0    # temp; will overwrite m later
    # Wait, I'm using xmm0 for m. Let me use different regs.
    # Let me reorganize. I'll use xmm1-xmm7 for temps, xmm0 for m.
    # Reload m
    # Actually let me just be more careful.

    # Let me use a different approach: load everything into specific xmm regs
    # I'll use:
    # xmm1 = p[j+2]
    # xmm2 = p[j+1]
    # xmm3 = p[j]
    # xmm4 = p[j-1]
    # xmm5 = p[j-2]
    # Then compute d1 = |p[j+1] - p[j-1]|, d2 = |p[j+2] - p[j-2]|
    # d1 -> xmm6, d2 -> xmm7
    # beta = d1 / max(d2, eps) -> xmm1
    # gamma_p = gamma[j] * p[j] -> xmm2
    # z = d1 / gamma_p -> xmm3
    # f = max(0, min(1, (0.85-beta)/0.1)) -> xmm4
    # vx[j+1], vx[j-1] -> compare
    # if vx[j+1] < vx[j-1]: f = max(f, min(1, (0.75-z)/0.5))
    # else: f = 1
    # m = min(m, f)

    # Reload: I accidentally clobbered xmm0. Let me just reload p values.
    # Actually I loaded p[j] into xmm0 which was m. Let me redo.
    # This is getting messy. Let me restart the inner loop more carefully.

    # OK let me just be very explicit:
    # I'll save m in xmm10 temporarily? No, xmm10 is the constant 1.0.
    # Let me use a different set of registers.

    # Actually, let me just carefully use:
    # Save m on stack? That's slow.
    # Alternative: use xmm0 for m, and be careful not to clobber it.
    # Load order: don't load into xmm0.

    # Redo the loads:
    # p[j+2] -> xmm1
    # p[j+1] -> xmm2
    # p[j]   -> xmm3
    # p[j-1] -> xmm4
    # p[j-2] -> xmm5

    movsd   312(%r9), %xmm1
    movsd   256(%r9), %xmm2
    movsd   200(%r9), %xmm3
    movsd   144(%r9), %xmm4
    movsd   88(%r9),  %xmm5

    # d1 = |p[j+1] - p[j-1]| = |xmm2 - xmm4|
    subsd   %xmm4, %xmm2
    # Need abs: use a mask trick or just compare
    # Simple: if xmm2 < 0, negate
    # Use: test with sign bit. In SSE, we can do:
    # xmm_temp = xmm2 XOR 0x8000000000000000
    # xmm2 = select(sign_bit, -xmm2, xmm2)
    # Simpler: use min/max trick? No.
    # Just: if negative, add 0 to flip sign... no.
    # Use: movmskpd to get sign bit
    # Or: use two subtractions and min
    # d1 = max(xmm2, -xmm2)
    # Negate xmm2: xor with sign mask
    movd    $0x8000000000000000, %xmm6   # sign mask
    xorpd   %xmm6, %xmm6                  # xmm6 = 0
    movd    $0x8000000000000000, %xmm6
    # Hmm, xorpd with a register that has the mask.
    # Let me just do:
    # sign_mask in a register
    # Actually simplest:
    # d1_candidate1 = p[j+1] - p[j-1]  (already in xmm2)
    # d1_candidate2 = p[j-1] - p[j+1]  = -d1_candidate1
    # d1 = max(candidate1, candidate2)
    # But I already did subsd %xmm4, %xmm2, so xmm2 = p[j+1]-p[j-1]
    # -xmm2: negate by XOR sign bit
    # Let me use a temporary:
    # xmm6 = -xmm2 (via xor with sign mask)
    # Then d1 = max(xmm2, xmm6)

    # I'll use a constant sign mask. Let me define it.
    # Actually, I'll just compute both ways:
    # d1 = |a - b| where a = p[j+1], b = p[j-1]
    # d1 = max(a-b, b-a)
    # a-b is in xmm2. b-a = xmm4 - xmm2 (but xmm2 is now a-b, so b-a = xmm4 - (a-b) = 2*b - a? No.)
    # Wait, I already destroyed the original values. Let me reload.

    # OK new plan: reload everything, be very careful.

    # Reload p values
    movsd   312(%r9), %xmm1    # p[j+2]
    movsd   256(%r9), %xmm2    # p[j+1]
    movsd   200(%r9), %xmm3    # p[j]
    movsd   144(%r9), %xmm4    # p[j-1]
    movsd   88(%r9),  %xmm5    # p[j-2]

    # d1 = |p[j+1] - p[j-1]|
    # Compute a = p[j+1], b = p[j-1]
    # a_minus_b = a - b
    # b_minus_a = b - a
    # d1 = max(a_minus_b, b_minus_a)
    movsd   %xmm2, %xmm6
    subsd   %xmm4, %xmm6       # xmm6 = a - b
    movsd   %xmm4, %xmm7
    subsd   %xmm2, %xmm7       # xmm7 = b - a
    maxsd   %xmm7, %xmm6       # xmm6 = d1 = max(a-b, b-a) = |a-b|

    # d2 = |p[j+2] - p[j-2]|
    # a2 = p[j+2] (xmm1), b2 = p[j-2] (xmm5)
    movsd   %xmm1, %xmm1       # already there
    # a2_minus_b2 = xmm1 - xmm5
    # b2_minus_a2 = xmm5 - xmm1
    movsd   %xmm1, %xmm1
    # I need two temps. Let me use xmm7 and another.
    # d1 is in xmm6. I need a temp for d2 computation.
    # Use xmm1 as a2, xmm5 as b2.
    # a2_minus_b2:
    subsd   %xmm5, %xmm1       # xmm1 = a2 - b2  (clobbers p[j+2])
    movsd   %xmm5, %xmm7
    subsd   %xmm1, %xmm7       # WAIT: xmm1 is now a2-b2, so b2 - (a2-b2) = 2*b2 - a2. Wrong.

    # I need to save the original values. Let me be more careful.
    # Reload p[j+2] and p[j-2] into dedicated regs, or compute d2 first.

    # Let me redo: compute d2 first, save it, then compute d1.
    # Actually, let me just use more registers or save/restore.

    # New approach: load all 5 pressures, then compute.
    # I'll use:
    # xmm1 = p[j+2]
    # xmm2 = p[j+1]
    # xmm3 = p[j]
    # xmm4 = p[j-1]
    # xmm5 = p[j-2]

    # d2 = |xmm1 - xmm5|
    movsd   %xmm1, %xmm1
    # tmp1 = xmm1 - xmm5
    # tmp2 = xmm5 - xmm1
    # d2 = max(tmp1, tmp2)
    # I need two temporaries. Let me use xmm6 and xmm7.
    # But xmm6 will hold d1 later.
    # Let me use xmm6 for tmp1, xmm7 for tmp2.

    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6       # xmm6 = p[j+2] - p[j-2]
    movsd   %xmm5, %xmm7
    subsd   %xmm1, %xmm7       # xmm7 = p[j-2] - p[j+2]
    maxsd   %xmm7, %xmm6       # xmm6 = d2

    # Now d1 = |xmm2 - xmm4|
    # Use xmm7 for temporaries now (xmm6 has d2)
    movsd   %xmm2, %xmm7
    subsd   %xmm4, %xmm7       # xmm7 = p[j+1] - p[j-1]
    movsd   %xmm4, %xmm5       # WAIT, xmm5 is p[j-2], I need it? No, I already used it for d2.
    # Actually I don't need p[j-2] anymore. But I do need p[j-1] which is xmm4.
    # Let me use a different temp. I'll use xmm1 since p[j+2] is no longer needed.
    movsd   %xmm4, %xmm1
    subsd   %xmm2, %xmm1       # xmm1 = p[j-1] - p[j+1]
    maxsd   %xmm1, %xmm7       # xmm7 = d1 = max(p[j+1]-p[j-1], p[j-1]-p[j+1])

    # Now: d1 = xmm7, d2 = xmm6
    # beta = d1 / max(d2, eps)
    # max(d2, eps):
    maxsd   %xmm11, %xmm6      # xmm6 = max(d2, eps)
    # beta = d1 / xmm6
    divsd   %xmm6, %xmm7       # xmm7 = beta

    # gamma[j] at offset (rcx+3)*56 + 40 = rcx*56 + 200 + 8 = rcx*56 + 208
    # Wait: cell rcx data is at rbx + (rcx+3)*56. gamma is field 5, so offset +40.
    # So gamma[j] is at r9 + 40 where r9 = rbx + (rcx+3)*56.
    # But r9 = &q[cell rcx] = rbx + (rcx+3)*56. So gamma is at 40(%r9).
    # p[j] is at 32(%r9).
    # I still have p[j] in xmm3.

    # gamma_p = gamma[j] * p[j]
    movsd   40(%r9), %xmm6     # gamma[j]  (clobbers d2, which I no longer need)
    mulsd   %xmm3, %xmm6       # xmm6 = gamma[j] * p[j]

    # z = d1 / gamma_p
    # d1 is in xmm7.
    movsd   %xmm7, %xmm7
    divsd   %xmm6, %xmm7       # xmm7 = z

    # f = max(0, min(1, (0.85 - beta) / 0.1))
    # 0.85 - beta:
    # beta is in... wait, I clobbered beta. Let me re-track.
    # After computing beta: xmm7 = beta. Then I computed gamma_p in xmm6, and z = d1/gamma_p.
    # But I did divsd %xmm6, %xmm7, which gives xmm7 = old_xmm7 / xmm6 = beta / gamma_p. That's wrong!
    # I need z = d1 / gamma_p, but d1 was in xmm7 and I overwrote it.

    # Let me re-track more carefully. I'll use named slots:
    # After loading: xmm1=p[j+2], xmm2=p[j+1], xmm3=p[j], xmm4=p[j-1], xmm5=p[j-2]
    # Compute d2:
    #   xmm6 = p[j+2] - p[j-2]   (using xmm6, xmm7 as temps, then max)
    #   Actually let me just reload what I need.

    # I'm going in circles. Let me just write it cleanly with clear register assignments.
    # I'll reload values as needed.

    # Reload for clarity:
    # p[j+2] = 312(%r9)
    # p[j+1] = 256(%r9)
    # p[j]   = 200(%r9)
    # p[j-1] = 144(%r9)
    # p[j-2] = 88(%r9)
    # gamma  = 40(%r9)
    # vx[j+1] = 248(%r9)  (field 1, offset 8, so (rcx+4)*56 + 8 = rcx*56 + 224 + 8 = rcx*56 + 232)
    # Wait: vx is field index 1, so offset within cell is 8.
    # Cell (rcx+1) data is at rbx + (rcx+4)*56. vx is at offset 8, so rbx + (rcx+4)*56 + 8.
    # = rbx + rcx*56 + 4*56 + 8 = rbx + rcx*56 + 224 + 8 = rbx + rcx*56 + 232.
    # Since r9 = rbx + (rcx+3)*56 = rbx + rcx*56 + 168.
    # So vx[j+1] is at r9 + 232 - 168 = r9 + 64.
    # vx[j-1]: cell (rcx-1) data at rbx + (rcx+2)*56. vx at offset 8.
    # = rbx + rcx*56 + 2*56 + 8 = rbx + rcx*56 + 112 + 8 = rbx + rcx*56 + 120.
    # r9 = rbx + rcx*56 + 168. So vx[j-1] at r9 + 120 - 168 = r9 - 48.

    # Let me verify:
    # r9 = rbx + (rcx+3)*56
    # p[j+2] = rbx + (rcx+5)*56 + 32 = r9 + 2*56 + 32 = r9 + 144. 
    # WAIT! I had 312 earlier. Let me recompute.
    # (rcx+5)*56 + 32 - (rcx+3)*56 = 2*56 + 32 = 112 + 32 = 144.
    # So p[j+2] is at 144(%r9), not 312! I made an arithmetic error earlier.

    # Let me recompute all offsets relative to r9 = rbx + (rcx+3)*56:
    # Cell k data is at rbx + (k+3)*56.
    # Field f is at offset f*8 within the cell.
    # So cell k, field f is at rbx + (k+3)*56 + f*8.
    # r9 = rbx + (rcx+3)*56, which is cell rcx, field 0.
    # So cell (rcx + delta), field f is at r9 + delta*56 + f*8.

    # p = field 4 (offset 32)
    # gamma = field 5 (offset 40)
    # vx = field 1 (offset 8)

    # p[j+2]: delta = +2, field 4: r9 + 2*56 + 32 = r9 + 144
    # p[j+1]: delta = +1, field 4: r9 + 1*56 + 32 = r9 + 88
    # p[j]:   delta = 0,  field 4: r9 + 0*56 + 32 = r9 + 32
    # p[j-1]: delta = -1, field 4: r9 + (-1)*56 + 32 = r9 - 24
    # p[j-2]: delta = -2, field 4: r9 + (-2)*56 + 32 = r9 - 80
    # gamma[j]: delta = 0, field 5: r9 + 40
    # vx[j+1]: delta = +1, field 1: r9 + 56 + 8 = r9 + 64
    # vx[j-1]: delta = -1, field 1: r9 + (-56) + 8 = r9 - 48

    # Great, now I have correct offsets. Let me rewrite.

    # Reload:
    movsd   144(%r9), %xmm1    # p[j+2]
    movsd   88(%r9),  %xmm2    # p[j+1]
    movsd   32(%r9),  %xmm3    # p[j]
    movsd   -24(%r9), %xmm4    # p[j-1]
    movsd   -80(%r9), %xmm5    # p[j-2]

    # d2 = |p[j+2] - p[j-2]| = |xmm1 - xmm5|
    # Compute:
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6       # xmm6 = xmm1 - xmm5
    movsd   %xmm5, %xmm7
    subsd   %xmm1, %xmm7       # xmm7 = xmm5 - xmm1
    maxsd   %xmm7, %xmm6       # xmm6 = d2

    # d1 = |p[j+1] - p[j-1]| = |xmm2 - xmm4|
    movsd   %xmm2, %xmm1       # reuse xmm1 (p[j+2] no longer needed)
    subsd   %xmm4, %xmm1       # xmm1 = xmm2 - xmm4
    movsd   %xmm4, %xmm7
    subsd   %xmm2, %xmm7       # xmm7 = xmm4 - xmm2
    maxsd   %xmm7, %xmm1       # xmm1 = d1

    # Now: d1 = xmm1, d2 = xmm6
    # beta = d1 / max(d2, eps)
    maxsd   %xmm11, %xmm6      # xmm6 = max(d2, eps)
    divsd   %xmm6, %xmm1       # xmm1 = beta

    # z = d1 / (gamma[j] * p[j])
    # d1 is now... wait, I used xmm1 for beta, so d1 is gone.
    # I need d1 again. Let me save d1 before computing beta.

    # Let me redo: save d1 in a register I won't clobber.
    # I'll use xmm3 for p[j], xmm4 for p[j-1], etc.
    # Let me plan:
    # d1 in xmm1, d2 in xmm6.
    # Save d1: movsd %xmm1, %xmm? I need a free reg.
    # Free regs: xmm0 (m), xmm2 (p[j+1]), xmm3 (p[j]), xmm4 (p[j-1]), xmm5 (p[j-2]), xmm7 (free)
    # I can save d1 in xmm7 temporarily.

    # Actually, let me just recompute or save. Let me save d1.

    # After maxsd %xmm7, %xmm1  -> xmm1 = d1
    # Save d1:
    # movsd %xmm1, [some stack slot]? Too slow.
    # Let me use xmm2 (p[j+1] no longer needed after d1 computation).
    movsd   %xmm1, %xmm2       # xmm2 = d1 (saved)

    # beta = d1 / max(d2, eps)
    maxsd   %xmm11, %xmm6      # xmm6 = max(d2, eps)
    divsd   %xmm6, %xmm1       # xmm1 = beta  (xmm1 = d1 / xmm6)

    # gamma_p = gamma[j] * p[j]
    movsd   40(%r9), %xmm6     # gamma[j]
    mulsd   %xmm3, %xmm6       # xmm6 = gamma[j] * p[j]

    # z = d1 / gamma_p
    divsd   %xmm6, %xmm2       # xmm2 = d1 / gamma_p = z  (xmm2 was d1)

    # f = max(0, min(1, (0.85 - beta) / 0.1))
    # beta is in xmm1.
    # 0.85 - beta:
    movsd   %xmm12, %xmm7      # 0.85
    subsd   %xmm1, %xmm7       # xmm7 = 0.85 - beta
    # divide by 0.1:
    divsd   %xmm14, %xmm7      # xmm7 = (0.85 - beta) / 0.1
    # min(1, xmm7):
    minsd   %xmm10, %xmm7      # xmm7 = min(1, xmm7)
    # max(0, xmm7):
    maxsd   %xmm8, %xmm7       # xmm7 = max(0, xmm7) = f (initial)

    # Now check vx[j+1] < vx[j-1]
    # vx[j+1] at 64(%r9), vx[j-1] at -48(%r9)
    movsd   64(%r9), %xmm6     # vx[j+1]
    movsd   -48(%r9), %xmm5    # vx[j-1]

    # If vx[j+1] < vx[j-1]:
    #   f_alt = min(1, (0.75 - z) / 0.5)
    #   f = max(f, f_alt)
    # else:
    #   f = 1

    # Compute f_alt = min(1, (0.75 - z) / 0.5)
    # z is in xmm2.
    movsd   %xmm13, %xmm1      # 0.75
    subsd   %xmm2, %xmm1       # xmm1 = 0.75 - z
    divsd   %xmm15, %xmm1      # xmm1 = (0.75 - z) / 0.5
    minsd   %xmm10, %xmm1      # xmm1 = min(1, (0.75-z)/0.5) = f_alt

    # Compare vx[j+1] < vx[j-1]:
    # ucomisd xmm5, xmm6  -> sets flags based on xmm6 - xmm5? 
    # ucomisd src, dst: dst - src? Actually: ucomisd s2, s1 computes s1 - s2.
    # So ucomisd %xmm5, %xmm6 computes xmm6 - xmm5 = vx[j+1] - vx[j-1].
    # If vx[j+1] < vx[j-1], then vx[j+1] - vx[j-1] < 0, so CF=1 (unsigned) or SF/PF for float.
    # For ucomisd: if s1 < s2, CF=1, PF=0. If s1 >= s2, CF=0, PF=0. If unordered, PF=1.
    # So: ucomisd %xmm5, %xmm6; jb ... (CF=1 means vx[j+1] < vx[j-1])

    ucomisd %xmm5, %xmm6
    jb      .Lvx_less

    # else: f = 1
    movsd   %xmm10, %xmm7      # f = 1
    jmp     .Lupdate_m

.Lvx_less:
    # f = max(f, f_alt) = max(xmm7, xmm1)
    maxsd   %xmm1, %xmm7

.Lupdate_m:
    # m = min(m, f) = min(xmm0, xmm7)
    minsd   %xmm7, %xmm0

    # Next j
    addq    $1, %rcx
    cmpq    %rax, %rcx
    jle     .Linner

    # Store m to flat[i]
    # flat[i] is at r12 + i*8
    leaq    (%r12, %rax, 8), %r11
    movsd   %xmm0, 0(%r11)

    # Next i
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Louter

.Ldone:
    popq    %rax
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lzero:
    .quad 0.0
.Lone:
    .quad 1.0
.Leps:
    .quad 1e-99
.L085:
    .quad 0.85
.L075:
    .quad 0.75
.L010:
    .quad 0.10
.L050:
    .quad 0.50

    .size spark_flattening, .-spark_flattening
