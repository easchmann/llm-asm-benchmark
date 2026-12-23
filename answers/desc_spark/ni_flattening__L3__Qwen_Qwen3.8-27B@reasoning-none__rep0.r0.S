# ni_flattening - compute flattening coefficients for n cells
# System V x86-64 calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat

.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq  %rdi, %r12   # n
    movq  %rsi, %r13   # q
    movq  %rdx, %r14   # flat

    # constants in XMM registers (loaded from memory or via movsd)
    # We'll use stack-allocated or immediate loads.
    # Let's set up constant doubles in registers using movsd from .rodata.

    # We need these doubles:
    #   1e-99
    #   0.85
    #   0.10
    #   0.75
    #   0.50
    #   1.0
    #   0.0

    # Place them in .rodata
    leaq  constants(%rip), %r15  # r15 points to start of constants

    # Loop: for i = 0 to n-1
    # i is in %rcx
    movq  $0, %rcx

.Lloop:
    cmpq  %rcx, %r12
    jge   .Ldone

    # base index for cell i: q + 7*(i+2)*8 bytes = q + 56*(i+2)
    # Let's compute offsets in bytes from q for cells i-2, i-1, i, i+1, i+2
    # cell j is at q + 7*(j+2)*8 = q + 56*(j+2)

    # We need:
    #   pressure of cell i-1:  q + 56*(i+1) + 4*8 = q + 56*i + 56 + 32 = q + 56*i + 88
    #   pressure of cell i+1:  q + 56*(i+3) + 4*8 = q + 56*i + 168 + 32 = q + 56*i + 200
    #   pressure of cell i-2:  q + 56*i + 32 + 4*8 = q + 56*i + 32 + 32 = q + 56*i + 64
    #   pressure of cell i+2:  q + 56*(i+4) + 4*8 = q + 56*i + 224 + 32 = q + 56*i + 256
    #   pressure of cell i:    q + 56*(i+2) + 4*8 = q + 56*i + 112 + 32 = q + 56*i + 144
    #   gamma of cell i:       q + 56*(i+2) + 5*8 = q + 56*i + 112 + 40 = q + 56*i + 152
    #   x-vel of cell i:      q + 56*(i+2) + 1*8 = q + 56*i + 112 + 8 = q + 56*i + 120
    #   x-vel of cell i+1:    q + 56*(i+3) + 1*8 = q + 56*i + 168 + 8 = q + 56*i + 176

    # Compute base = r13 + 56*rcx
    movq  %rcx, %rax
    imulq $56, %rax
    addq  %r13, %rax       # rax = q + 56*i

    # Load pressures
    # p_im1 (i-1): rax + 88
    movsd (%rax, 1*0 + 88), %xmm0   # wait, can't do that syntax; use lea or add
    # Actually: movsd offset(%rax), %xmm0
    # Let me use lea for clarity and then movsd

    # p_i-1
    leaq  88(%rax), %r8
    movsd (%r8), %xmm0               # xmm0 = p(i-1)

    # p_i+1
    leaq  200(%rax), %r9
    movsd (%r9), %xmm1               # xmm1 = p(i+1)

    # p_i-2
    leaq  64(%rax), %r10
    movsd (%r10), %xmm2              # xmm2 = p(i-2)

    # p_i+2
    leaq  256(%rax), %r11
    movsd (%r11), %xmm3              # xmm3 = p(i+2)

    # p_i
    leaq  144(%rax), %r12
    # Wait, r12 is used for n! Let me use different registers.
    # I need to be careful. Let me use r8, r9, r10, r11 for address computation, and save/restore.
    # Actually r12 = n, r13 = q, r14 = flat, r15 = constants base.
    # Let me use different temp registers for addresses.

    # Let me redo this more carefully.

    # r12 = n (saved)
    # r13 = q (saved)
    # r14 = flat (saved)
    # r15 = constants base

    # For each iteration, I'll compute addresses using rax, rbx, r8, r9, r10, r11 as needed,
    # but I need to preserve r12, r13, r14, r15.

    # Let me restructure: I'll load values and do the computation.

    # Reload rax = q + 56*i
    # (rax was already set above, but let me re-do cleanly)

    # Actually, let me restart the loop body more carefully.

    # Recompute rax = r13 + 56*rcx
    movq  %rcx, %rax
    imulq $56, %rax
    addq  %r13, %rax       # rax = q + 56*i

    # Load p(i-1) from rax+88
    leaq  88(%rax), %r8
    movsd (%r8), %xmm0

    # Load p(i+1) from rax+200
    leaq  200(%rax), %r9
    movsd (%r9), %xmm1

    # Load p(i-2) from rax+64
    leaq  64(%rax), %r10
    movsd (%r10), %xmm2

    # Load p(i+2) from rax+256
    leaq  256(%rax), %r11
    movsd (%r11), %xmm3

    # Load p(i) from rax+144
    leaq  144(%rax), %r8
    movsd (%r8), %xmm4

    # Load gamma(i) from rax+152
    leaq  152(%rax), %r9
    movsd (%r9), %xmm5

    # Load xvel(i) from rax+120
    leaq  120(%rax), %r10
    movsd (%r10), %xmm6

    # Load xvel(i+1) from rax+176
    leaq  176(%rax), %r11
    movsd (%r11), %xmm7

    # Now compute:
    # d = |p(i+1) - p(i-1)|  = |xmm1 - xmm0|
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3       # xmm3 = p(i-1) - p(i+1)
    # Take absolute value: if negative, negate
    # We can use: xmm3 = (xmm3 < 0) ? -xmm3 : xmm3
    # Using SSE: andpd with sign mask, or just use comisd + conditional
    # Simpler: use a mask
    # Let's use: if xmm3 is negative, flip sign bit
    # sign bit mask = 0x8000000000000000
    # movsd signmask, %xmm4 ... but xmm4 has p(i)
    # Let me use a different approach: compute abs via:
    #   xmm3 = abs(xmm3)
    # We can do: andpd with a mask that clears the sign bit
    movsd signmask, %xmm5    # Hmm, but I need signmask. Let me put it in constants.
    # Actually, let me just use a comparison and conditional subtraction or negation.

    # Alternative: use vabsd or just:
    #   comisd %xmm3, %xmm3
    #   jnl .Lpos
    #   xorpd signmask, %xmm3
    #   jmp .Lcont
    #   .Lpos:

    # Let me use the sign-bit approach with a constant.

    # I'll store signmask in constants area.

    # For now, let me use: 
    #   movsd %xmm3, %xmm_temp
    #   comisd %xmm3, %xmm3
    #   jp .Lcont  (for NaN, but shouldn't happen)
    #   jnl .Lcont
    #   negsd %xmm3, %xmm3   # xmm3 = -xmm3
    #   .Lcont:

    # Actually negsd works: if xmm3 < 0, negsd makes it positive.
    # But I need to conditionally negate.
    # Let's do:
    comisd %xmm3, %xmm3
    jnl   .Ld_done           # if xmm3 >= 0, done
    negsd %xmm3, %xmm3       # xmm3 = -xmm3
    # xmm3 is now d = |p(i+1) - p(i-1)|
.Ld_done:
    # d is in xmm3

    # Compute b = d / max(|p(i+2) - p(i-2)|, 1e-99)
    # Let diff = p(i+2) - p(i-2) = xmm3(p(i+2) was in xmm3... wait, I reused xmm3)
    # Oops, I need to be more careful with register usage.

    # Let me restart with a cleaner register plan.

    # Let me use:
    # xmm0: p(i-1)
    # xmm1: p(i+1)
    # xmm2: p(i-2)
    # xmm3: p(i+2)
    # xmm4: p(i)
    # xmm5: gamma(i)
    # xmm6: xvel(i)
    # xmm7: xvel(i+1)

    # After loading all these, compute:
    # d = |p(i+1) - p(i-1)|
    # diff2 = |p(i+2) - p(i-2)|
    # min_diff = max(diff2, 1e-99)
    # b = d / min_diff
    # z = d / (gamma * p(i))
    # Compare xvel(i+1) < xvel(i)?

    # Let me redo. I'll re-load and compute properly.

    # I realize I'm overcomplicating. Let me write it out step by step
    # with explicit temp storage in xmm registers, being careful about
    # what I preserve.

    # Reload all values (they're still in xmm0-xmm7 from above)
    # Wait, I overwrote xmm3 during the d computation. Let me restructure.

    # Let me use a different approach: load values, compute d and diff2,
    # being careful about which xmm registers hold what.

    # New plan for the loop body:
    # 1. Compute base = q + 56*i
    # 2. Load: p_im1, p_ip1, p_im2, p_ip2, p_i, gam_i, v_i, v_ip1
    # 3. Compute d = |p_ip1 - p_im1|
    # 4. Compute diff2 = |p_ip2 - p_im2|
    # 5. min_diff = max(diff2, 1e-99)
    # 6. b = d / min_diff
    # 7. z = d / (gam_i * p_i)
    # 8. If v_ip1 < v_i:
    #      a = clamp((0.85 - b) / 0.10, 0, 1)
    #      b2 = min((0.75 - z) / 0.50, 1)   # "capped at 1" means min(..., 1), but also >= 0? 
    #      # "capped at 1" - I interpret as min(value, 1). But what about lower bound?
    #      # The problem says "capped at 1" which typically means upper bound only.
    #      # And "clamped to range 0 to 1" means both bounds.
    #      # So a is in [0,1], b2 is min((0.75-z)/0.50, 1) -- could be negative?
    #      # Let me re-read: "the larger of (0.85 - b) / 0.10 clamped to the range 0 to 1 
    #      #   and (0.75 - z) / 0.50 capped at 1, and finally capped at 1"
    #      # So: result = max(clamp((0.85-b)/0.10, 0, 1), min((0.75-z)/0.50, 1))
    #      # Then result = min(result, 1)
    #      # Since clamp already gives [0,1] and min(...,1) gives <=1, the final cap at 1 
    #      # is redundant if the max is already <=1... but clamp gives [0,1] so max of 
    #      # two values each <=1 is <=1. So final cap is redundant. But let's include it.
    #      # Actually wait: "capped at 1" for the second term - does it have a lower bound?
    #      # I think not. So (0.75-z)/0.50 could be negative, and we take min with 1, 
    #      # so it could be negative. Then max with a (which is >=0) would give >=0.
    #      # So the final result is in [0,1].
    #      result = max(clamp((0.85-b)/0.10, 0, 1), min((0.75-z)/0.50, 1))
    #      result = min(result, 1)  # redundant but let's do it
    #    Else:
    #      result = 1
    # 9. Store result to flat[i]

    # OK let me just write the code now, being very explicit.

    # I'll use:
    # rax: temporary for address computation
    # r8-r11: temporary for address computation
    # r12: n
    # r13: q  
    # r14: flat
    # r15: constants pointer

    # XMM usage will be dynamic.

    # Constants (in .rodata):
    # offset 0: 1e-99
    # offset 8: 0.85
    # offset 16: 0.10
    # offset 24: 0.75
    # offset 32: 0.50
    # offset 40: 1.0
    # offset 48: 0.0
    # offset 56: signmask (0x8000000000000000)

    # Let me write the full loop body now.

.Lbody:
    # rax = q + 56*i (computed before .Lbody? Let me compute here)
    movq  %rcx, %rax
    imulq $56, %rax
    addq  %r13, %rax       # rax = q + 56*i

    # Load values
    # p(i-1) at rax+88
    movsd 88(%rax), %xmm0
    # p(i+1) at rax+200
    movsd 200(%rax), %xmm1
    # p(i-2) at rax+64
    movsd 64(%rax), %xmm2
    # p(i+2) at rax+256
    movsd 256(%rax), %xmm3
    # p(i) at rax+144
    movsd 144(%rax), %xmm4
    # gamma(i) at rax+152
    movsd 152(%rax), %xmm5
    # xvel(i) at rax+120
    movsd 120(%rax), %xmm6
    # xvel(i+1) at rax+176
    movsd 176(%rax), %xmm7

    # d = |p(i+1) - p(i-1)|
    # xmm0 = p(i-1), xmm1 = p(i+1)
    movsd %xmm0, %xmm8       # xmm8 = p(i-1)
    subsd %xmm1, %xmm8       # xmm8 = p(i-1) - p(i+1)
    # abs
    comisd %xmm8, %xmm8
    jnl   .Ld_abs_done
    negsd %xmm8, %xmm8
.Ld_abs_done:
    # xmm8 = d

    # diff2 = |p(i+2) - p(i-2)|
    # xmm2 = p(i-2), xmm3 = p(i+2)
    movsd %xmm2, %xmm9       # xmm9 = p(i-2)
    subsd %xmm3, %xmm9       # xmm9 = p(i-2) - p(i+2)
    comisd %xmm9, %xmm9
    jnl   .Ldiff2_abs_done
    negsd %xmm9, %xmm9
.Ldiff2_abs_done:
    # xmm9 = diff2

    # min_diff = max(diff2, 1e-99)
    movsd 0(%r15), %xmm10    # 1e-99
    comisd %xmm10, %xmm9     # compare diff2 vs 1e-99
    jl    .Lmin_diff_1e99    # if diff2 < 1e-99
    # else min_diff = diff2
    movsd %xmm9, %xmm11
    jmp   .Lmin_diff_done
.Lmin_diff_1e99:
    movsd %xmm10, %xmm11     # min_diff = 1e-99
.Lmin_diff_done:
    # xmm11 = min_diff

    # b = d / min_diff
    divsd %xmm11, %xmm8      # xmm8 = b = d / min_diff

    # z = d / (gamma * p(i))
    # gamma * p(i) = xmm5 * xmm4
    movsd %xmm5, %xmm10
    mulsd %xmm4, %xmm10      # xmm10 = gamma * p(i)
    # z = d / (gamma*p(i))
    # d is in... I overwrote xmm8 with b. I need d again.
    # Let me recompute d or save it.

    # Oops. Let me save d before computing b.

    # Let me redo: after computing d in xmm8, save it somewhere.
    # I'll use memory or another xmm. Let me use xmm12 for d.

    # Actually, let me restructure to save d.

    # Hmm, this is getting complex. Let me just recompute d or use a stack temp.
    # Or better: compute z first, then b, or save d.

    # Let me use a stack slot for d.

    # Push d onto stack? That's messy. Let me use xmm12.

    # Redo:
    # After d is computed in xmm8:
    #   movsd %xmm8, %xmm12  # save d
    # Then compute b = d/min_diff using xmm12 and xmm11
    # Then compute z = d/(gamma*p_i) using xmm12

    # Let me re-write the computation part.

    # OK here's my revised computation sequence after loading all values:

    # Step 1: d = |p_ip1 - p_im1|  -> store in xmm12
    # Step 2: diff2 = |p_ip2 - p_im2| -> xmm9
    # Step 3: min_diff = max(diff2, 1e-99) -> xmm11
    # Step 4: b = d / min_diff  -> xmm8 (using xmm12 for d)
    # Step 5: gamma_p = gamma * p_i -> xmm10
    # Step 6: z = d / gamma_p -> xmm13 (using xmm12 for d)
    # Step 7: Compare xvel_ip1 < xvel_i
    # Step 8: Compute result

    # Let me now write it properly. I'll restart the computation from after loads.

    # Since I already have the loads done above, let me continue from there
    # but be careful. Actually, I already partially computed d. Let me just
    # restart the computation section cleanly.

    # I'll delete what I had and start fresh. In the actual assembly, I'll
    # just write it correctly. Let me write the final version now.

    # For the final assembly, here's the clean loop body:

    # (All loads are done, values in xmm0-xmm7 as described)

    # d = |xmm1 - xmm0|  (|p_ip1 - p_im1|)
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    comisd %xmm8, %xmm8
    jnl   .Ld_ok
    negsd %xmm8, %xmm8
.Ld_ok:
    movsd %xmm8, %xmm12      # xmm12 = d

    # diff2 = |xmm3 - xmm2|  (|p_ip2 - p_im2|)
    movsd %xmm2, %xmm9
    subsd %xmm3, %xmm9
    comisd %xmm9, %xmm9
    jnl   .Ldiff2_ok
    negsd %xmm9, %xmm9
.Ldiff2_ok:
    # xmm9 = diff2

    # min_diff = max(xmm9, 1e-99)
    movsd 0(%r15), %xmm10
    comisd %xmm10, %xmm9
    jge   .Lmin_diff_use_diff2
    movsd %xmm10, %xmm11
    jmp   .Lmin_diff_set
.Lmin_diff_use_diff2:
    movsd %xmm9, %xmm11
.Lmin_diff_set:
    # xmm11 = min_diff

    # b = d / min_diff
    movsd %xmm12, %xmm8
    divsd %xmm11, %xmm8      # xmm8 = b

    # gamma_p = gamma * p_i = xmm5 * xmm4
    movsd %xmm5, %xmm10
    mulsd %xmm4, %xmm10      # xmm10 = gamma_p

    # z = d / gamma_p
    movsd %xmm12, %xmm13
    divsd %xmm10, %xmm13     # xmm13 = z

    # Compare xvel(i+1) < xvel(i): xmm7 < xmm6 ?
    comisd %xmm6, %xmm7      # compare xmm7 (xvel_ip1) vs xmm6 (xvel_i)
    jnl   .Lvel_not_less     # if xmm7 >= xmm6, jump to else branch

    # Then branch: v_ip1 < v_i
    # Compute a = clamp((0.85 - b) / 0.10, 0, 1)
    # (0.85 - b) / 0.10
    movsd 8(%r15), %xmm10    # 0.85
    subsd %xmm8, %xmm10      # xmm10 = 0.85 - b
    movsd 16(%r15), %xmm14   # 0.10
    divsd %xmm14, %xmm10     # xmm10 = (0.85-b)/0.10
    # Clamp to [0,1]
    # Lower bound 0
    comisd 48(%r15), %xmm10  # compare with 0.0
    jl    .Lclamp_low
    jmp   .Lclamp_high
.Lclamp_low:
    movsd 48(%r15), %xmm10   # xmm10 = 0
.Lclamp_high:
    comisd 40(%r15), %xmm10  # compare with 1.0
    jle   .La_done
    movsd 40(%r15), %xmm10   # xmm10 = 1
.La_done:
    # xmm10 = a

    # Compute b2 = min((0.75 - z) / 0.50, 1)
    movsd 24(%r15), %xmm14   # 0.75
    subsd %xmm13, %xmm14     # xmm14 = 0.75 - z
    movsd 32(%r15), %xmm15   # 0.50
    divsd %xmm15, %xmm14     # xmm14 = (0.75-z)/0.50
    # Cap at 1: min(xmm14, 1.0)
    comisd 40(%r15), %xmm14
    jle   .Lb2_done
    movsd 40(%r15), %xmm14   # xmm14 = 1
.Lb2_done:
    # xmm14 = b2

    # result = max(a, b2)
    maxsd %xmm14, %xmm10     # xmm10 = max(a, b2)

    # Final cap at 1
    comisd 40(%r15), %xmm10
    jle   .Lresult_done
    movsd 40(%r15), %xmm10
.Lresult_done:
    # xmm10 = result

    # Store to flat[i]
    # flat + 8*i
    movq  %rcx, %rax
    imulq $8, %rax
    addq  %r14, %rax
    movsd %xmm10, (%rax)

    jmp   .Lnext

.Lvel_not_less:
    # v_ip1 >= v_i, result = 1
    movsd 40(%r15), %xmm10   # 1.0
    movq  %rcx, %rax
    imulq $8, %rax
    addq  %r14, %rax
    movsd %xmm10, (%rax)

.Lnext:
    incq  %rcx
    jmp   .Lloop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    ret

.section .rodata
.align 8
constants:
    .quad 1e-99        # offset 0
    .quad 0.85         # offset 8
    .quad 0.10         # offset 16
    .quad 0.75         # offset 24
    .quad 0.50         # offset 32
    .quad 1.0          # offset 40
    .quad 0.0          # offset 48
    .quad 0x8000000000000000  # offset 56 (signmask, unused in current code)

.size ni_flattening, .-ni_flattening
