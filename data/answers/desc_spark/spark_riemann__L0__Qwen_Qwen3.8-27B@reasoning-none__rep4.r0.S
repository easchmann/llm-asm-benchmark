    .file   "spark_riemann.S"
    .globl  spark_riemann
    .type   spark_riemann, @function
    .text

    # System V x86-64 calling convention:
    # 1: %rdi = n
    # 2: %rsi = qm
    # 3: %rdx = qp
    # 4: %rcx = shock
    # 5: %r8  = hybrid
    # 6: %r9  = tiny (as pointer to double? No, tiny is a double. 
    #           But the signature says "double tiny". 
    #           On x86-64 Linux, integer/pointer args go in %rdi, %rsi, %rdx, %rcx, %r8, %r9.
    #           Floating point args go in %xmm0, %xmm1, ...
    #           The function signature is:
    #           void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
    #           So:
    #           n: %rdi
    #           qm: %rsi
    #           qp: %rdx
    #           shock: %rcx
    #           hybrid: %r8
    #           tiny: %xmm0 (6th argument, first FP)
    #           flux: %rdi? No, the 7th integer argument. 
    #           Wait, the order is:
    #           1. n (int) -> %rdi
    #           2. qm (ptr) -> %rsi
    #           3. qp (ptr) -> %rdx
    #           4. shock (ptr) -> %rcx
    #           5. hybrid (int) -> %r8
    #           6. tiny (double) -> %xmm0
    #           7. flux (ptr) -> %r9 (next integer register after %r8)
    #
    # Let's verify:
    # Integer/pointer args: %rdi, %rsi, %rdx, %rcx, %r8, %r9, %r10, %r11
    # FP args: %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7
    #
    # Args:
    # n: %rdi
    # qm: %rsi
    # qp: %rdx
    # shock: %rcx
    # hybrid: %r8
    # tiny: %xmm0
    # flux: %r9

spark_riemann:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    # Save tiny from %xmm0
    movapd  %xmm0, %xmm0  # no op, but let's move it to a register we hold
    # We'll use %xmm14, %xmm15 for scratch maybe? Or just spill tiny to stack.
    # Let's keep tiny in %xmm10 for safety.
    movapd  %xmm0, %xmm10

    # n is in %rdi. Let's copy to %r12 as loop counter variable (remaining iterations)
    movq    %rdi, %r12    # %r12 = n

    # %r13 = qm (base)
    movq    %rsi, %r13
    # %r14 = qp (base)
    movq    %rdx, %r14
    # %r15 = shock (base)
    movq    %rcx, %r15
    # %rax = hybrid
    movq    %r8, %rax     # %rax = hybrid (0 or 1)
    # %rbx = flux (base)
    movq    %r9, %rbx

    # %r11 = f (face index, 0 to n)
    # We'll iterate f from 0 to n inclusive.

    movq    $0, %r11       # f = 0

.L100:                      # loop: f from 0 to n
    # Check if f > n
    cmpl    $-1, %r12      # if n < 0? n>=1 per spec, but let's check termination
    # Actually, simpler: compare %r11 with n
    cmpq    %r12, %r11
    jg      .L200           # if f > n, done

    # Compute L = qp + 7 * f, R = qm + 7 * (f + 1)
    # 7 * f
    movq    %r11, %r10
    leaq    (%r11, %r11*2), %r10   # 3*f
    leaq    (%r10, %r10*2), %r10   # 6*f
    addq    %r11, %r10             # 7*f
    # L = qp + 7*f
    leaq    (%r14, %r10*8), %r10   # L in %r10 (qp is double*)
    
    # R = qm + 7*(f+1)
    leaq    1(%r11), %r11          # temp: f+1
    movq    %r11, %rcx             # save f+1 for later
    leaq    (%rcx, %rcx*2), %r11   # 3*(f+1)
    leaq    (%r11, %r11*2), %r11   # 6*(f+1)
    addq    %rcx, %r11             # 7*(f+1)
    leaq    (%r13, %r11*8), %r11   # R in %r11 (qm is double*)

    # F = flux + 5*f
    movq    %r12, %rax             # dummy, need original f
    # We overwrote %r11. Let's recompute or use a different reg.
    # Let's use %r10 for L, %r11 for R, and need F.
    # Let's restore f. We have %r12 = n, original f was in %r11 but we clobbered it.
    # Let's use %r14, %r15 are bases. Let's use %rax, %rbx, %rcx, %rdx, %r8-r11.
    # %rbx = flux base.
    # Let's recompute 7*f for L and R properly.
    # Let's restart with cleaner register allocation.

    # Actually, let's use a different approach.
    # %r12 = n
    # %r13 = qm
    # %r14 = qp
    # %r15 = shock
    # %rax  = hybrid
    # %rbx  = flux
    # %r10  = f (loop var)
    
    # Let's redo the pointer calc using %r10 = f
    # L = qp + 7*f
    movq    %r10, %rax
    leaq    (%r10, %r10*2), %rax
    leaq    (%rax, %rax*2), %rax
    addq    %r10, %rax
    leaq    (%r14, %rax*8), %rax   # L in %rax

    # R = qm + 7*(f+1)
    leaq    1(%r10), %rax
    movq    %rax, %r8
    leaq    (%r8, %r8*2), %r8
    leaq    (%r8, %r8*2), %r8
    addq    %r8, %r8               # 7*(f+1)
    leaq    (%r13, %r8*8), %r8     # R in %r8

    # F = flux + 5*f
    movq    %r10, %r9
    leaq    (%r9, %r9*2), %r9      # 3*f
    leaq    (%r9, %r9*2), %r9      # 6*f? No, 3*f + 3*f = 6*f? 
    # 5*f = f + 4*f = f + (f*2)*2
    movq    %r10, %r9
    leaq    (%r10, %r10*2), %r9    # 3*f
    leaq    (%r9, %r10*2), %r9     # 3*f + 2*f = 5*f
    leaq    (%rbx, %r9*8), %r9     # F in %r9

    # Load L values: rL=L[0], uL=L[1], vLy=L[2], vLz=L[3], pL=L[4], gL=L[5], rhoeL=L[6]
    movsd   (%rax), %xmm0          # rL
    movsd   8(%rax), %xmm1         # uL
    movsd   16(%rax), %xmm2        # vLy
    movsd   24(%rax), %xmm3        # vLz
    movsd   32(%rax), %xmm4        # pL
    movsd   40(%rax), %xmm5        # gL
    movsd   48(%rax), %xmm6        # rhoeL

    # Load R values: rR=R[0], uR=R[1], vRy=R[2], vRz=R[3], pR=R[4], gR=R[5], rhoeR=R[6]
    movsd   (%r8), %xmm7           # rR
    movsd   8(%r8), %xmm8          # uR
    movsd   16(%r8), %xmm9         # vRy
    movsd   24(%r8), %xmm10        # vRz -- WAIT, %xmm10 holds tiny. Clobber!
    
    # Spill tiny
    # Let's use %xmm11 for tiny
    # Reload tiny from stack or keep it safe.
    # Let's just spill tiny to stack and reload when needed.
    # Or use a different register for R values.
    
    # Let's restart with cleaner FP register usage.
    # We need many doubles. Let's use %xmm0-%xmm15.
    # %xmm10 was tiny. Let's keep tiny in %xmm14.
    # Let's re-plan.
    
    # This is getting complex. Let me write it step by step carefully.

    .L150:  # main body for face f
    # %r10 = f
    # %r12 = n
    # %r13 = qm base
    # %r14 = qp base
    # %r15 = shock base
    # %rax = hybrid
    # %rbx = flux base
    
    # L = qp + 7*f
    movq    %r10, %rax
    leaq    (%r10, %r10*2), %rax
    leaq    (%rax, %rax*2), %rax
    addq    %r10, %rax
    leaq    (%r14, %rax*8), %rax   # L

    # R = qm + 7*(f+1)
    leaq    1(%r10), %rax
    movq    %rax, %r8
    leaq    (%r8, %r8*2), %r8
    leaq    (%r8, %r8*2), %r8
    addq    %r8, %r8
    leaq    (%r13, %r8*8), %r8     # R

    # F = flux + 5*f
    movq    %r10, %r9
    leaq    (%r10, %r10*2), %r9
    leaq    (%r9, %r10*2), %r9
    leaq    (%rbx, %r9*8), %r9     # F

    # Load L[0..6]
    movsd   (%rax), %xmm0          # rL
    movsd   8(%rax), %xmm1         # uL
    movsd   16(%rax), %xmm2        # vLy
    movsd   24(%rax), %xmm3        # vLz
    movsd   32(%rax), %xmm4        # pL
    movsd   40(%rax), %xmm5        # gL
    movsd   48(%rax), %xmm6        # rhoeL

    # Load R[0..6]
    movsd   (%r8), %xmm7           # rR
    movsd   8(%r8), %xmm8          # uR
    movsd   16(%r8), %xmm9         # vRy
    movsd   24(%r8), %xmm10        # vRz
    movsd   32(%r8), %xmm11        # pR
    movsd   40(%r8), %xmm12        # gR
    movsd   48(%r8), %xmm13        # rhoeR

    # Check tiny conditions:
    # if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) || (pL < tiny && pL > 0) || (pR < tiny && pR > 0))
    # tiny is in %xmm14 (let's assume we kept it there)
    
    # We need to compare rL with tiny and 0.
    # rL > 0 and rL < tiny
    ucomisd %xmm14, %xmm0          # rL vs tiny
    ja      .L210                   # if rL > tiny, skip this check (but others might trigger)
    ja      .L210                   # actually ucomisd sets flags: above, below, unordered
    # Let's do it properly:
    # rL < tiny AND rL > 0
    # ucomisd tiny, rL -> ZF=1 if equal, CF=1 if rL > tiny, PF=1 if unordered
    # We want rL < tiny AND rL > 0
    # First check rL > 0: ucomisd %xmm0, zero_xmm? 
    # Simpler: 
    # if rL <= 0, skip. if rL >= tiny, skip.
    # else trigger.
    
    # Let's create a zero xmm
    xorpd   %xmm15, %xmm15         # zero in %xmm15
    
    # Check rL: rL > 0 and rL < tiny
    ucomisd %xmm0, %xmm15          # rL vs 0
    jbe     .L220                   # if rL <= 0, skip rL check
    ucomisd %xmm14, %xmm0          # tiny vs rL
    jae     .L220                   # if tiny >= rL (i.e., rL <= tiny), skip rL check
    # If we get here, rL > 0 and rL < tiny? 
    # ucomisd tiny, rL: 
    #   if tiny > rL, CF=0, ZF=0
    #   if tiny == rL, ZF=1
    #   if tiny < rL, CF=1
    # jae jumps if tiny >= rL (CF=0 and ZF=0 -> no jump, CF=1 -> jump? No)
    # jae jumps if ZF=0 and CF=0. So if tiny > rL, no jump. If tiny < rL, CF=1, jump.
    # So jae jumps if tiny >= rL? No. 
    # ucomisd src, dst: compares src and dst.
    # ucomisd tiny, rL: compares tiny and rL.
    # If tiny > rL: CF=0, ZF=0. jae (CF=0,ZF=0) -> jumps.
    # If tiny < rL: CF=1, ZF=0. jae -> no jump.
    # If tiny == rL: CF=0, ZF=1. jae -> no jump.
    # So jae jumps if tiny >= rL.
    # We want to skip if rL >= tiny. So jae is correct for skipping.
    # Wait, we want to trigger if rL < tiny. So if rL < tiny, we do NOT jump.
    # So if we reach here without jumping, rL < tiny.
    # And we already checked rL > 0.
    # So if we reach here, condition is true.
    
    .L220:
    # Check rR: rR > 0 and rR < tiny
    ucomisd %xmm7, %xmm15
    jbe     .L230
    ucomisd %xmm14, %xmm7
    jae     .L230
    # Trigger
    jmp     .L240                   # set F to zero and continue

    .L230:
    # Check pL: pL > 0 and pL < tiny
    ucomisd %xmm4, %xmm15
    jbe     .L235
    ucomisd %xmm14, %xmm4
    jae     .L235
    jmp     .L240

    .L235:
    # Check pR: pR > 0 and pR < tiny
    ucomisd %xmm11, %xmm15
    jbe     .L236
    ucomisd %xmm14, %xmm11
    jae     .L236
    jmp     .L240

    .L236:
    # Normal path
    .L250:
    # cL = sqrt(gL * pL / rL), cR = sqrt(gR * pR / rR)
    mulsd   %xmm4, %xmm5           # gL * pL
    divsd   %xmm0, %xmm5           # (gL * pL) / rL
    sqrtsd  %xmm5, %xmm5           # cL in %xmm5
    
    mulsd   %xmm11, %xmm12         # gR * pR
    divsd   %xmm7, %xmm12          # (gR * pR) / rR
    sqrtsd  %xmm12, %xmm12         # cR in %xmm12

    # SL = min(uL - cL, uR - cR)
    subsd   %xmm5, %xmm1           # uL - cL in %xmm1
    movsd   %xmm8, %xmm10          # uR in %xmm10
    subsd   %xmm12, %xmm10         # uR - cR in %xmm10
    minsd   %xmm10, %xmm1          # SL = min in %xmm1

    # SR = max(uL + cL, uR + cR)
    addsd   %xmm5, %xmm11          # need uL + cL. %xmm1 was uL, but we used it.
    # Let's reload or keep uL separately.
    # Let's use %xmm16? No, only 16 xmm.
    # Let's redo:
    # cL in %xmm5, cR in %xmm12
    # uL in %xmm1? No, %xmm1 was uL, then uL-cL.
    # Let's keep uL in %xmm17? No.
    # Let's use stack or re-load.
    
    # Let's restructure:
    # After loading, we have:
    # %xmm0=rL, %xmm1=uL, %xmm2=vLy, %xmm3=vLz, %xmm4=pL, %xmm5=gL, %xmm6=rhoeL
    # %xmm7=rR, %xmm8=uR, %xmm9=vRy, %xmm10=vRz, %xmm11=pR, %xmm12=gR, %xmm13=rhoeR
    # %xmm14=tiny, %xmm15=zero

    # cL = sqrt(gL*pL/rL) -> %xmm5 (was gL, now cL)
    # cR = sqrt(gR*pR/rR) -> %xmm12 (was gR, now cR)
    
    # SL = min(uL - cL, uR - cR)
    movsd   %xmm1, %xmm2           # save uL? No, %xmm2 is vLy.
    # Let's use %xmm2, %xmm3, %xmm6, %xmm9, %xmm13 for scratch if needed, or stack.
    # Let's just compute SL and SR carefully.
    
    # uL - cL
    movsd   %xmm1, %xmm16          # can't, no xmm16.
    # Let's use %xmm2 (vLy) temporarily? We need vLy later.
    # Let's spill to stack.
    
    # Stack layout:
    # 16(%rsp) = rL? No, let's use dedicated slots.
    # Let's allocate 8 slots of 8 bytes = 64 bytes on stack for temporaries.
    
    # Actually, let's just re-load uL when needed. It's in memory.
    
    # SL = min(uL - cL, uR - cR)
    movsd   %xmm1, %xmm2           # temp uL in %xmm2
    subsd   %xmm5, %xmm2           # uL - cL in %xmm2
    movsd   %xmm8, %xmm3           # temp uR in %xmm3
    subsd   %xmm12, %xmm3          # uR - cR in %xmm3
    minsd   %xmm3, %xmm2           # SL in %xmm2
    
    # SR = max(uL + cL, uR + cR)
    movsd   %xmm1, %xmm3           # temp uL in %xmm3
    addsd   %xmm5, %xmm3           # uL + cL in %xmm3
    movsd   %xmm8, %xmm4           # temp uR in %xmm4 (pL was in %xmm4, but we saved pL? No)
    # We clobbered %xmm4 (pL). Let's reload pL or keep it.
    # Let's reload pL from L+32.
    movsd   32(%rax), %xmm4        # pL again
    # No, %xmm4 was pL. We overwrote it? 
    # In the cR calc: mulsd %xmm11, %xmm12 -> %xmm12. divsd %xmm7, %xmm12. sqrtsd.
    # %xmm4 was untouched.
    # But we used %xmm4 for "uR" temp? No, I wrote movsd %xmm8, %xmm4. That overwrites pL!
    # Let's fix: use %xmm6 (rhoeL) or %xmm9 (vRy) or stack.
    
    # This is getting messy. Let's use stack for all intermediate doubles.
    
    # Let's start over with a clean stack-based approach for the core computation.
    # We'll spill L and R values to stack.
    
    # Stack:
    # 8(%rsp) = f
    # 16(%rsp) = L ptr
    # 24(%rsp) = R ptr
    # 32(%rsp) = F ptr
    # 40(%rsp) = rL
    # 48(%rsp) = uL
    # 56(%rsp) = vLy
    # 64(%rsp) = vLz
    # 72(%rsp) = pL
    # 80(%rsp) = gL
    # 88(%rsp) = rhoeL
    # 96(%rsp) = rR
    # 104(%rsp) = uR
    # 112(%rsp) = vRy
    # 120(%rsp) = vRz
    # 128(%rsp) = pR
    # 136(%rsp) = gR
    # 144(%rsp) = rhoeR
    # 152(%rsp) = cL
    # 160(%rsp) = cR
    # 168(%rsp) = SL
    # 176(%rsp) = SR
    # 184(%rsp) = u2L
    # 192(%rsp) = u2R
    # 200(%rsp) = UL[0..4] (40 bytes)
    # 240(%rsp) = UR[0..4] (40 bytes)
    # 280(%rsp) = FL[0..4] (40 bytes)
    # 320(%rsp) = FR[0..4] (40 bytes)
    # 360(%rsp) = qs
    # 368(%rsp) = nL
    # 376(%rsp) = dL
    # 384(%rsp) = nR
    # 392(%rsp) = dR
    # 400(%rsp) = ps
    # 408(%rsp) = S
    # 416(%rsp) = US[0..4] (40 bytes)
    # 456(%rsp) = scratch
    
    # Total ~ 500 bytes. Let's allocate 512.
    
    subq    $512, %rsp
    
    # Save f, L, R, F
    movq    %r10, 8(%rsp)
    movq    %rax, 16(%rsp)         # L
    movq    %r8, 24(%rsp)          # R
    movq    %r9, 32(%rsp)          # F
    
    # Load L
    movq    16(%rsp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rsp), %xmm0         # Oops, 8(%rsp) is f. 
    # Let's use the pointers.
    movq    16(%rsp), %rax
    movsd   (%rax), %xmm0
    movapd  %xmm0, 40(%rsp)        # rL
    movsd   8(%rax), %xmm0
    movapd  %xmm0, 48(%rsp)        # uL
    movsd   16(%rax), %xmm0
    movapd  %xmm0, 56(%rsp)        # vLy
    movsd   24(%rax), %xmm0
    movapd  %xmm0, 64(%rsp)        # vLz
    movsd   32(%rax), %xmm0
    movapd  %xmm0, 72(%rsp)        # pL
    movsd   40(%rax), %xmm0
    movapd  %xmm0, 80(%rsp)        # gL
    movsd   48(%rax), %xmm0
    movapd  %xmm0, 88(%rsp)        # rhoeL
    
    # Load R
    movq    24(%rsp), %rax
    movsd   (%rax), %xmm0
    movapd  %xmm0, 96(%rsp)        # rR
    movsd   8(%rax), %xmm0
    movapd  %xmm0, 104(%rsp)       # uR
    movsd   16(%rax), %xmm0
    movapd  %xmm0, 112(%rsp)       # vRy
    movsd   24(%rax), %xmm0
    movapd  %xmm0, 120(%rsp)       # vRz
    movsd   32(%rax), %xmm0
    movapd  %xmm0, 128(%rsp)       # pR
    movsd   40(%rax), %xmm0
    movapd  %xmm0, 136(%rsp)       # gR
    movsd   48(%rax), %xmm0
    movapd  %xmm0, 144(%rsp)       # rhoeR
    
    # Tiny check
    # Load tiny into %xmm0
    # We didn't save tiny to stack. Let's do that.
    # tiny was in %xmm10? No, we never saved it properly.
    # Let's save tiny to stack at start.
    
    # I'll add tiny saving at the very beginning.
    
    .L200:  # (reached if f > n)
    addq    $512, %rsp
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .L240:  # set F to zero
    movq    32(%rsp), %rax         # F
    # F[0..4] = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .L110

    .L110:  # increment f
    addq    $1, %r10
    cmpq    %r12, %r10
    jle     .L100
    jmp     .L200

    .L210:  # (placeholder)
    jmp     .L236

    .L230:
    .L235:
    .L236:
    .L250:
    # Continue with computation using stack values
    # cL = sqrt(gL * pL / rL)
    movsd   80(%rsp), %xmm0        # gL
    mulsd   72(%rsp), %xmm0        # gL * pL
    divsd   40(%rsp), %xmm0        # / rL
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, 152(%rsp)       # cL

    # cR = sqrt(gR * pR / rR)
    movsd   136(%rsp), %xmm0       # gR
    mulsd   128(%rsp), %xmm0       # gR * pR
    divsd   96(%rsp), %xmm0        # / rR
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, 160(%rsp)       # cR

    # SL = min(uL - cL, uR - cR)
    movsd   48(%rsp), %xmm0        # uL
    subsd   152(%rsp), %xmm0       # - cL
    movapd  %xmm0, 168(%rsp)       # temp
    movsd   104(%rsp), %xmm0       # uR
    subsd   160(%rsp), %xmm0       # - cR
    minsd   168(%rsp), %xmm0       # SL
    movapd  %xmm0, 168(%rsp)       # SL

    # SR = max(uL + cL, uR + cR)
    movsd   48(%rsp), %xmm0        # uL
    addsd   152(%rsp), %xmm0       # + cL
    movapd  %xmm0, 176(%rsp)       # temp
    movsd   104(%rsp), %xmm0       # uR
    addsd   160(%rsp), %xmm0       # + cR
    maxsd   176(%rsp), %xmm0       # SR
    movapd  %xmm0, 176(%rsp)       # SR

    # u2L = uL^2 + vLy^2 + vLz^2
    movsd   48(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    movapd  %xmm0, 184(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    addsd   184(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, 184(%rsp)       # u2L

    # u2R = uR^2 + vRy^2 + vRz^2
    movsd   104(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movapd  %xmm0, 192(%rsp)
    movsd   112(%rsp), %xmm0
    mulsd   112(%rsp), %xmm0
    addsd   192(%rsp), %xmm0
    movsd   120(%rsp), %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, 192(%rsp)       # u2R

    # UL[0] = rL
    movsd   40(%rsp), 200(%rsp)
    # UL[1] = rL * uL
    movsd   40(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    movapd  %xmm0, 208(%rsp)
    # UL[2] = rL * vLy
    movsd   40(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    movapd  %xmm0, 216(%rsp)
    # UL[3] = rL * vLz
    movsd   40(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movapd  %xmm0, 224(%rsp)
    # UL[4] = 0.5 * rL * u2L + rhoeL
    movsd   40(%rsp), %xmm0
    mulsd   184(%rsp), %xmm0
    movsd   $-0.5, %xmm1           # constant -0.5? Or use 0.5 and sub?
    # Let's load 0.5
    .LC0:
    .value  .LC0, 0x3fe0000000000000  # 0.5
    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   88(%rsp), %xmm0
    movapd  %xmm0, 232(%rsp)

    # UR[0] = rR
    movsd   96(%rsp), 240(%rsp)
    # UR[1] = rR * uR
    movsd   96(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movapd  %xmm0, 248(%rsp)
    # UR[2] = rR * vRy
    movsd   96(%rsp), %xmm0
    mulsd   112(%rsp), %xmm0
    movapd  %xmm0, 256(%rsp)
    # UR[3] = rR * vRz
    movsd   96(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0
    movapd  %xmm0, 264(%rsp)
    # UR[4] = 0.5 * rR * u2R + rhoeR
    movsd   96(%rsp), %xmm0
    mulsd   192(%rsp), %xmm0
    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   144(%rsp), %xmm0
    movapd  %xmm0, 272(%rsp)

    # FL[0] = rL * uL
    movsd   40(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    movapd  %xmm0, 280(%rsp)
    # FL[1] = FL[0] * uL + pL
    movsd   280(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    addsd   72(%rsp), %xmm0
    movapd  %xmm0, 288(%rsp)
    # FL[2] = FL[0] * vLy
    movsd   280(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    movapd  %xmm0, 296(%rsp)
    # FL[3] = FL[0] * vLz
    movsd   280(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movapd  %xmm0, 304(%rsp)
    # FL[4] = (UL[4] + pL) * uL
    movsd   232(%rsp), %xmm0
    addsd   72(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    movapd  %xmm0, 312(%rsp)

    # FR[0] = rR * uR
    movsd   96(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movapd  %xmm0, 320(%rsp)
    # FR[1] = FR[0] * uR + pR
    movsd   320(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    addsd   128(%rsp), %xmm0
    movapd  %xmm0, 328(%rsp)
    # FR[2] = FR[0] * vRy
    movsd   320(%rsp), %xmm0
    mulsd   112(%rsp), %xmm0
    movapd  %xmm0, 336(%rsp)
    # FR[3] = FR[0] * vRz
    movsd   320(%rsp), %xmm0
    mulsd   120(%rsp), %xmm0
    movapd  %xmm0, 344(%rsp)
    # FR[4] = (UR[4] + pR) * uR
    movsd   272(%rsp), %xmm0
    addsd   128(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movapd  %xmm0, 352(%rsp)

    # Check hybrid and shock
    testq   %rax, %rax             # hybrid?
    jz      .L260
    # Check shock[f] || shock[f+1]
    movq    %r10, %rcx
    movq    (%r15, %rcx*8), %rcx
    testq   %rcx, %rcx
    jnz     .L270
    leaq    1(%r10), %rcx
    movq    (%r15, %rcx*8), %rcx
    testq   %rcx, %rcx
    jz      .L260
    .L270:
    # Hybrid shock path
    # if SL > 0
    movsd   168(%rsp), %xmm0
    ucomisd 32(%rsp), %xmm0        # wrong, compare with 0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .L280
    # if SR < 0
    movsd   176(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .L290
    # else: F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    jmp     .L300
    .L280:
    # F = FL
    movq    32(%rsp), %rax
    leaq    280(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110
    .L290:
    # F = FR
    movq    32(%rsp), %rax
    leaq    320(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110
    .L300:
    # F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    movsd   176(%rsp), %xmm0       # SR
    movsd   168(%rsp), %xmm1       # SL
    subsd   %xmm1, %xmm0           # SR - SL
    movapd  %xmm0, 360(%rsp)       # denom
    movq    32(%rsp), %rax
    leaq    280(%rsp), %rcx        # FL
    leaq    320(%rsp), %rdx        # FR
    leaq    200(%rsp), %r8         # UL
    leaq    240(%rsp), %r9         # UR
    movsd   176(%rsp), %xmm2       # SR
    movsd   168(%rsp), %xmm3       # SL
    mulsd   %xmm3, %xmm2           # SR * SL
    movapd  %xmm2, 368(%rsp)       # SRSL
    .L310:
    movq    $0, %r10               # v
    .L311:
    cmpq    $5, %r10
    jge     .L312
    # F[v] = (SR * FL[v] - SL * FR[v] + SRSL * (UR[v] - UL[v])) / denom
    movsd   (%rcx, %r10*8), %xmm4
    movsd   %xmm2, %xmm5           # SR
    mulsd   %xmm4, %xmm5           # SR * FL[v]
    movsd   (%rdx, %r10*8), %xmm4
    movsd   %xmm3, %xmm6           # SL
    mulsd   %xmm4, %xmm6           # SL * FR[v]
    subsd   %xmm6, %xmm5           # SR*FL - SL*FR
    movsd   (%r9, %r10*8), %xmm4   # UR[v]
    movsd   (%r8, %r10*8), %xmm6   # UL[v]
    subsd   %xmm6, %xmm4           # UR - UL
    movsd   368(%rsp), %xmm6       # SRSL
    mulsd   %xmm4, %xmm6           # SRSL * (UR-UL)
    addsd   %xmm6, %xmm5           # + SRSL*(UR-UL)
    divsd   360(%rsp), %xmm5       # / denom
    movsd   %xmm5, (%rax, %r10*8)
    addq    $1, %r10
    jmp     .L311
    .L312:
    jmp     .L110

    .L260:
    # Normal path
    # if SL >= 0
    movsd   168(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L320
    # SL < 0, compute qs
    .L330:
    # qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR) / (rR * (SR - uR) - rL * (SL - uL))
    movsd   96(%rsp), %xmm0        # rR
    mulsd   104(%rsp), %xmm0       # * uR
    movsd   176(%rsp), %xmm1       # SR
    subsd   104(%rsp), %xmm1       # - uR
    mulsd   %xmm1, %xmm0           # rR*uR*(SR-uR)
    movapd  %xmm0, 360(%rsp)
    movsd   40(%rsp), %xmm0        # rL
    mulsd   48(%rsp), %xmm0        # * uL
    movsd   168(%rsp), %xmm1       # SL
    subsd   48(%rsp), %xmm1        # - uL
    mulsd   %xmm1, %xmm0           # rL*uL*(SL-uL)
    movsd   360(%rsp), %xmm1
    subsd   %xmm0, %xmm1           # - rL*uL*(SL-uL)
    addsd   72(%rsp), %xmm1        # + pL
    subsd   128(%rsp), %xmm1       # - pR
    movapd  %xmm1, 360(%rsp)       # numerator

    # denominator: rR * (SR - uR) - rL * (SL - uL)
    movsd   96(%rsp), %xmm0        # rR
    movsd   176(%rsp), %xmm1       # SR
    subsd   104(%rsp), %xmm1       # - uR
    mulsd   %xmm1, %xmm0
    movsd   40(%rsp), %xmm1        # rL
    movsd   168(%rsp), %xmm2       # SL
    subsd   48(%rsp), %xmm2        # - uL
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm0, 368(%rsp)       # denominator

    movsd   360(%rsp), %xmm0
    divsd   368(%rsp), %xmm0
    movapd  %xmm0, 360(%rsp)       # qs

    # nL = SL - uL
    movsd   168(%rsp), %xmm0
    subsd   48(%rsp), %xmm0
    movapd  %xmm0, 368(%rsp)       # nL
    # dL = SL - qs
    movsd   168(%rsp), %xmm0
    subsd   360(%rsp), %xmm0
    movapd  %xmm0, 376(%rsp)       # dL
    # nR = SR - uR
    movsd   176(%rsp), %xmm0
    subsd   104(%rsp), %xmm0
    movapd  %xmm0, 384(%rsp)       # nR
    # dR = SR - qs
    movsd   176(%rsp), %xmm0
    subsd   360(%rsp), %xmm0
    movapd  %xmm0, 392(%rsp)       # dR
    # ps = rL * nL * (qs - uL) + pL
    movsd   40(%rsp), %xmm0        # rL
    mulsd   368(%rsp), %xmm0       # * nL
    movsd   360(%rsp), %xmm1       # qs
    subsd   48(%rsp), %xmm1        # - uL
    mulsd   %xmm1, %xmm0
    addsd   72(%rsp), %xmm0        # + pL
    movapd  %xmm0, 400(%rsp)       # ps

    # if qs >= 0
    movsd   360(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L340
    # if SR >= 0
    movsd   176(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .L350
    # else F = FR
    movq    32(%rsp), %rax
    leaq    320(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110

    .L340:
    # S = SL, U = UL, FF = FL
    movsd   168(%rsp), %xmm0
    movapd  %xmm0, 408(%rsp)       # S
    leaq    200(%rsp), %r8         # U = UL
    leaq    280(%rsp), %rdx        # FF = FL
    # US[0] = UL[0] * nL / dL
    movsd   200(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 416(%rsp)
    # US[1] = US[0] * qs
    movsd   416(%rsp), %xmm0
    mulsd   360(%rsp), %xmm0
    movapd  %xmm0, 424(%rsp)
    # US[2] = UL[2] * nL / dL
    movsd   216(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 432(%rsp)
    # US[3] = UL[3] * nL / dL
    movsd   224(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 440(%rsp)
    # US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
    movsd   232(%rsp), %xmm0
    mulsd   368(%rsp), %xmm0
    divsd   376(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)
    movsd   400(%rsp), %xmm0       # ps
    mulsd   360(%rsp), %xmm0       # * qs
    movsd   72(%rsp), %xmm1        # pL
    mulsd   48(%rsp), %xmm1        # * uL
    subsd   %xmm1, %xmm0
    divsd   376(%rsp), %xmm0       # / dL
    addsd   448(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)
    jmp     .L360

    .L350:
    # S = SR, U = UR, FF = FR
    movsd   176(%rsp), %xmm0
    movapd  %xmm0, 408(%rsp)       # S
    leaq    240(%rsp), %r8         # U = UR
    leaq    320(%rsp), %rdx        # FF = FR
    # US[0] = UR[0] * nR / dR
    movsd   240(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 416(%rsp)
    # US[1] = US[0] * qs
    movsd   416(%rsp), %xmm0
    mulsd   360(%rsp), %xmm0
    movapd  %xmm0, 424(%rsp)
    # US[2] = UR[2] * nR / dR
    movsd   256(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 432(%rsp)
    # US[3] = UR[3] * nR / dR
    movsd   264(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 440(%rsp)
    # US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR
    movsd   272(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    divsd   392(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)
    movsd   400(%rsp), %xmm0       # ps
    mulsd   360(%rsp), %xmm0       # * qs
    movsd   128(%rsp), %xmm1       # pR
    mulsd   104(%rsp), %xmm1       # * uR
    subsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0       # / dR
    addsd   448(%rsp), %xmm0
    movapd  %xmm0, 448(%rsp)

    .L360:
    # F[v] = FF[v] + S * (US[v] - U[v])
    movq    32(%rsp), %rax
    leaq    416(%rsp), %rcx        # US
    movsd   408(%rsp), %xmm0       # S
    .L370:
    movq    $0, %r10
    .L371:
    cmpq    $5, %r10
    jge     .L372
    movsd   (%rdx, %r10*8), %xmm1
    movsd   (%rcx, %r10*8), %xmm2
    movsd   (%r8, %r10*8), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rax, %r10*8)
    addq    $1, %r10
    jmp     .L371
    .L372:
    jmp     .L110

    .L320:
    # SL >= 0, F = FL
    movq    32(%rsp), %rax
    leaq    280(%rsp), %rcx
    movsd   (%rcx), 0(%rax)
    movsd   8(%rcx), 8(%rax)
    movsd   16(%rcx), 16(%rax)
    movsd   24(%rcx), 24(%rax)
    movsd   32(%rcx), 32(%rax)
    jmp     .L110

    # Need to save tiny to stack at start
    # Let's add that in the prologue

    .size spark_riemann, .-spark_riemann
    .section .rodata
    .align 8
.LC0:
    .value .LC0, 0x3fe0000000000000  # 0.5

    # Fix: We need to save tiny to stack at the very beginning.
    # Let's rewrite the prologue to include that.
    # I'll adjust the code above to save tiny.
    
    # Actually, the code above is a draft. Let me clean it up and ensure tiny is saved.
    
    # I'll create the final version now.
