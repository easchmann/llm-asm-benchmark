    .file   "spark_shockdetect.s"
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4
spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $32, %rsp          # space for scratch (align stack for potential 16-byte uses)

    # System V ABI x86-64:
    #   rdi = n (long)
    #   rsi = q (const double *)
    #   rdx = tiny (double)
    #   rcx = shock (long *)

    movq    %rdi, %r15         # n
    movq    %rsi, %r14         # q base
    movsd   %xmm0, %xmm15      # tiny in xmm15
    movq    %rcx, %r13         # shock
    movq    %rdx, %rbx         # tiny as long? No, tiny is double. Keep in xmm.
    # Actually rdx is the third arg which is tiny (double). We loaded it into xmm15 via xmm0? No.
    # Let's re-load properly.

    # rdi = n, rsi = q, rdx = tiny (double), rcx = shock
    movq    %rdi, %r15         # n
    movq    %rsi, %r14         # q
    movsd   (%rdx), %xmm15     # tiny? No, rdx is a pointer? 
    # Wait, System V: doubles are passed in xmm registers!
    # rdi = n (long)
    # rsi = q (pointer)
    # xmm0 = tiny (double)
    # rcx = shock (pointer)
    # Let me re-check System V ABI for x86-64 Linux:
    # Integers/pointers: rdi, rsi, rdx, rcx, r8, r9
    # SSE registers: xmm0, xmm1, ...
    # So: rdi = n, rsi = q, xmm0 = tiny, rcx = shock
    # Yes! So:

    movq    %rdi, %r15         # n
    movq    %rsi, %r14         # q
    movsd   %xmm0, %xmm15      # tiny
    movq    %rcx, %r13         # shock

    # DBL_MAX = 1.7976931348623157e+308 = 0x7FEFFFFFFFFFFFFF8000000000000000
    # Let's load DBL_MAX into a register for comparison
    # We'll use a helper approach: load the bits

    # Constant for 0.5
    # 0.5 = 0x3FE0000000000000
    # Constant for 0.1
    # 0.1 = 0x3FB999999999999A

    # Loop: for i = 0 to n-1
    movq    $0, %r12           # i
    jmp     .Lcheck_done

.Louter_loop:
    # Initialize minp = DBL_MAX, minc = DBL_MAX
    # DBL_MAX bits: 0x7FEFFFFFFFFFFFFF8000000000000000
    # We can't easily load a 64-bit constant into xmm in one instruction without memory.
    # Let's use a memory location or construct it.
    # Actually, we can compare without explicitly having DBL_MAX by using the fact that
    # any finite double is less than DBL_MAX. But NaN handling... 
    # Simpler: load DBL_MAX from a constant pool or just use the first value as min.
    # Since the inner loop runs exactly 3 times (ii = i-1, i, i+1), we can just
    # unroll it and compute min of 3 values directly.

    # ii = i-1, i, i+1
    # For each ii, compute p = Q(ii, PRES) and c = sound(q, ii, tiny)
    # Q(ii, PRES) = q[7*(ii+1)+4]
    # Q(ii, DENS) = q[7*(ii+1)+0]
    # Q(ii, GAMC) = q[7*(ii+1)+5]

    # Let's compute for ii = i-1:
    # index = 7*(i-1+1) = 7*i
    # For ii = i:
    # index = 7*(i+1)
    # For ii = i+1:
    # index = 7*(i+1+1) = 7*(i+2)

    # Compute sound for ii:
    # r = Q(ii, DENS)
    # c = sqrt(Q(ii, GAMC) * Q(ii, PRES) / (r > tiny ? r : tiny))

    # Let's define a helper to compute sound at cell ii (where ii is in %r10):
    # We'll use %r10 = ii
    # base = q + 7*(ii+1)*8 bytes = q + 56*(ii+1) bytes

    # For ii = i-1:
    movq    %r12, %r10
    movq    %r10, %rax
    subq    $1, %rax
    leaq    1(%rax), %rax     # ii+1 = i
    leaq    (%r14,%rax,56), %rax  # q + 7*(i)*8 = q + 56*i

    # DENS at [rax+0]
    movsd   (%rax), %xmm0
    # PRES at [rax+32]
    movsd   32(%rax), %xmm1
    # GAMC at [rax+40]
    movsd   40(%rax), %xmm2

    # r = DENS, check r > tiny ? r : tiny
    # tiny is in xmm15
    # Use ucomisd
    movsd   %xmm15, %xmm3
    ucomisd %xmm0, %xmm3
    jb      .Ldens_ok_0       # if tiny < dens (SF=0, ZF=0, CF=0), use dens
    # else use tiny
    # Actually ucomisd compares xmm3 (tiny) with xmm0 (dens)
    # SF=1 means unordered (NaN), CF=1 means tiny > dens
    # We want: if dens > tiny then dens else tiny
    # If tiny >= dens, use tiny. If tiny < dens, use dens.
    # ucomisd tiny, dens: 
    #   If tiny < dens: CF=0, SF=0 -> use dens (xmm0)
    #   If tiny >= dens: CF=1 or SF=1 -> use tiny (xmm15)
    # Wait, let me be careful.
    # ucomisd src, dst: compares dst - src
    # If we do ucomisd %xmm15, %xmm3 where xmm3=tiny, then it compares tiny - tiny = 0? No.
    # Let me redo: I want to compare dens (xmm0) with tiny (xmm15).
    # Let me use: ucomisd %xmm0, %xmm15  # compares tiny - dens
    # If tiny > dens: CF=0, SF=0
    # If tiny == dens: ZF=1
    # If tiny < dens: CF=1
    # So if CF=1 (tiny < dens), use dens. Else use tiny.

    # I already have xmm3 = tiny. Let me compare properly.
    # ucomisd %xmm0, %xmm3   # compares xmm3 - xmm0 = tiny - dens
    # If tiny - dens > 0: CF=0, SF=0
    # If tiny - dens < 0: CF=1, SF=0
    # If tiny - dens == 0: ZF=1
    # So if CF=1, tiny < dens, use dens (xmm0)
    # Otherwise use tiny (xmm15)

    ucomisd %xmm0, %xmm3
    jae     .Luse_tiny_0     # if tiny >= dens, use tiny
.Ldens_ok_0:
    movsd   %xmm0, %xmm4     # use dens
    jmp     .Lden_done_0
.Luse_tiny_0:
    movsd   %xmm15, %xmm4    # use tiny
.Lden_done_0:

    # c = sqrt(GAMC * PRES / den)
    # xmm2 = GAMC, xmm1 = PRES, xmm4 = den
    mulsd   %xmm1, %xmm2     # GAMC * PRES
    divsd   %xmm4, %xmm2     # (GAMC * PRES) / den
    sqrtsd  %xmm2, %xmm2     # sqrt -> c in xmm2
    # p in xmm1, c in xmm2

    # ii = i:
    leaq    (%r14,%r12,56), %rax   # q + 56*i... wait, for ii=i, index = 7*(i+1), so offset = 56*(i+1)
    # Actually: Q(i, v) = q[7*(i+1)+v], so for ii=i, offset from q = 7*(i+1)*8 = 56*(i+1)
    leaq    1(%r12), %rax
    leaq    (%r14,%rax,56), %rax

    movsd   (%rax), %xmm0        # DENS
    movsd   32(%rax), %xmm1      # PRES
    movsd   40(%rax), %xmm2      # GAMC

    movsd   %xmm15, %xmm3
    ucomisd %xmm0, %xmm3
    jae     .Luse_tiny_1
.Ldens_ok_1:
    movsd   %xmm0, %xmm4
    jmp     .Lden_done_1
.Luse_tiny_1:
    movsd   %xmm15, %xmm4
.Lden_done_1:

    mulsd   %xmm1, %xmm2
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2
    # p in xmm1, c in xmm2

    # ii = i+1:
    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax

    movsd   (%rax), %xmm0        # DENS
    movsd   32(%rax), %xmm1      # PRES
    movsd   40(%rax), %xmm2      # GAMC

    movsd   %xmm15, %xmm3
    ucomisd %xmm0, %xmm3
    jae     .Luse_tiny_2
.Ldens_ok_2:
    movsd   %xmm0, %xmm4
    jmp     .Lden_done_2
.Luse_tiny_2:
    movsd   %xmm15, %xmm4
.Lden_done_2:

    mulsd   %xmm1, %xmm2
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2

    # Now we have 3 pairs:
    # Cell i-1: p=xmm? We overwrote. Let me restructure.
    # I need to save each (p, c) pair. Let me redo with more careful register usage.

    # Let me restart the computation more carefully using memory or more registers.
    # I'll use the following approach: compute all 3 (p,c) pairs and store them,
    # then find minp and minc.

    # Actually, let me use a different strategy. Since I can use many registers,
    # let me compute them one at a time and track the min.

    # Clear scratch space? Let me just use xmm registers carefully.
    # I'll compute for ii=i-1 first, save p and c.
    # Then ii=i, compare and update min.
    # Then ii=i+1, compare and update min.

    # But I already overwrote registers. Let me redo the whole thing cleanly.

    # Let me use a cleaner approach with explicit save/restore or use memory.
    # I'll use the stack for intermediate values.

    # Actually, let me just be more careful with register allocation.
    # Available xmm: xmm0-xmm15 (16 total)
    # I'll use:
    # xmm15 = tiny (constant)
    # For each cell, I compute p and c, then compare with current min.

    # Let me redo:

    # minp and minc start at DBL_MAX. But instead of loading DBL_MAX,
    # I'll initialize with the first cell's values, then compare with the other two.

    # Cell i-1:
    leaq    (%r14,%r12,56), %rax   # 7*(i-1+1)*8 = 56*i
    movsd   (%rax), %xmm0        # DENS[i-1]
    movsd   32(%rax), %xmm1      # PRES[i-1]
    movsd   40(%rax), %xmm2      # GAMC[i-1]

    # sound for i-1
    movsd   %xmm15, %xmm3
    ucomisd %xmm0, %xmm3
    jae     .Luse_tiny_a
    movsd   %xmm0, %xmm4
    jmp     .Lden_done_a
.Luse_tiny_a:
    movsd   %xmm15, %xmm4
.Lden_done_a:
    mulsd   %xmm1, %xmm2
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2
    # p_a = xmm1, c_a = xmm2
    movsd   %xmm1, %xmm5     # save p_a
    movsd   %xmm2, %xmm6     # save c_a

    # minp = p_a, minc = c_a initially
    movsd   %xmm5, %xmm7     # minp
    movsd   %xmm6, %xmm8     # minc

    # Cell i:
    leaq    1(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    movsd   (%rax), %xmm0        # DENS[i]
    movsd   32(%rax), %xmm1      # PRES[i]
    movsd   40(%rax), %xmm2      # GAMC[i]

    movsd   %xmm15, %xmm3
    ucomisd %xmm0, %xmm3
    jae     .Luse_tiny_b
    movsd   %xmm0, %xmm4
    jmp     .Lden_done_b
.Luse_tiny_b:
    movsd   %xmm15, %xmm4
.Lden_done_b:
    mulsd   %xmm1, %xmm2
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2
    # p_b = xmm1, c_b = xmm2

    # minp = min(minp, p_b)
    # Use minsd
    minsd   %xmm1, %xmm7     # xmm7 = min(xmm7, xmm1)
    # minc = min(minc, c_b)
    minsd   %xmm2, %xmm8     # xmm8 = min(xmm8, xmm2)

    # Cell i+1:
    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    movsd   (%rax), %xmm0        # DENS[i+1]
    movsd   32(%rax), %xmm1      # PRES[i+1]
    movsd   40(%rax), %xmm2      # GAMC[i+1]

    movsd   %xmm15, %xmm3
    ucomisd %xmm0, %xmm3
    jae     .Luse_tiny_c
    movsd   %xmm0, %xmm4
    jmp     .Lden_done_c
.Luse_tiny_c:
    movsd   %xmm15, %xmm4
.Lden_done_c:
    mulsd   %xmm1, %xmm2
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2
    # p_c = xmm1, c_c = xmm2

    # minp = min(minp, p_c)
    minsd   %xmm1, %xmm7     # xmm7 = minp
    minsd   %xmm2, %xmm8     # xmm8 = minc

    # Now compute divv and gradp
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX) = q[7*(i+1+1)+1] = q[7*(i+2)+1], offset = 56*(i+2) + 8
    # Q(i-1, VELX) = q[7*(i-1+1)+1] = q[7*i+1], offset = 56*i + 8

    leaq    (%r14,%r12,56), %rax   # base for i-1: 56*i
    addq    $8, %rax                 # +8 for VELX
    movsd   (%rax), %xmm9            # VELX[i-1]

    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax     # 56*(i+2)
    addq    $8, %rax                 # +8 for VELX
    movsd   (%rax), %xmm10           # VELX[i+1]

    subsd   %xmm9, %xmm10            # VELX[i+1] - VELX[i-1]
    # 0.5 constant
    # Let me load 0.5
    # 0.5 = 0x3FE0000000000000
    movq    $0x3FE0000000000000, %r11
    movq    %r11, %xmm11
    mulpd   %xmm11, %xmm10           # Actually mulpd for scalar? Use mulsd
    # Let me use mulsd properly
    # First load 0.5 properly
    # I'll use a constant on the stack or just multiply by shifting.
    # Simpler: use a dedicated load.
    
    # Let me use a different approach for 0.5
    # 0.5 = 2^-1, so I can use scaleb or just multiply.
    # Let me just load it from a constant.
    
    # Actually, I can compute 0.5*x by doing x * 0.5 using a preloaded constant.
    # Let me store 0.5 in memory or use a trick.
    # For now, let me use a constant in a register loaded from immediate.

    # I'll reload 0.5 properly:
    # movq $0x3FE0000000000000, %r11
    # movq %r11, %xmm11  -- this doesn't work for xmm directly in AT&T for 128-bit.
    # I need to use movq to lower 64 bits and upper 64 bits are 0, which is fine for double.
    # Actually for a double, only lower 64 bits matter. movq r/m, xmm moves 64 bits.
    # So:
    # movq $0x3FE0000000000000, %xmm11  # loads lower 64 bits, upper zero

    movq    $0x3FE0000000000000, %xmm11
    mulsd   %xmm11, %xmm10             # divv = 0.5 * (VELX[i+1] - VELX[i-1])

    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # Q(i+1, PRES) = 56*(i+2) + 32
    # Q(i-1, PRES) = 56*i + 32

    leaq    (%r14,%r12,56), %rax
    addq    $32, %rax
    movsd   (%rax), %xmm9              # PRES[i-1]

    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    addq    $32, %rax
    movsd   (%rax), %xmm10             # PRES[i+1] (overwriting divv, but we saved it? No, we need both)

    # Oops, I overwrote xmm10 (divv). Let me save divv first.
    # Let me redo this section.

    # Let me restructure: compute divv, save it, then compute gradp.

    # Actually, let me just redo the divv/gradp computation with proper saves.

    # Re-compute divv:
    leaq    (%r14,%r12,56), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm9              # VELX[i-1]

    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    addq    $8, %rax
    movsd   (%rax), %xmm10             # VELX[i+1]

    subsd   %xmm9, %xmm10
    movq    $0x3FE0000000000000, %xmm11
    mulsd   %xmm11, %xmm10             # divv in xmm10

    # gradp:
    leaq    (%r14,%r12,56), %rax
    addq    $32, %rax
    movsd   (%rax), %xmm9              # PRES[i-1]

    leaq    2(%r12), %rax
    leaq    (%r14,%rax,56), %rax
    addq    $32, %rax
    movsd   (%rax), %xmm12             # PRES[i+1]

    subsd   %xmm9, %xmm12
    movq    $0x3FE0000000000000, %xmm11
    mulsd   %xmm11, %xmm12             # gradp_signed in xmm12

    # gradp = |gradp_signed|
    # If gradp_signed < 0, negate it.
    # Use andpd with 0x7FFFFFFFFFFFFFFF to get absolute value.
    movq    $0x7FFFFFFFFFFFFFFF, %xmm11
    andpd   %xmm11, %xmm12             # gradp = abs(gradp_signed) in xmm12

    # Condition 1: gradp >= 0.5 * minp
    # 0.5 * minp:
    movq    $0x3FE0000000000000, %xmm11
    mulsd   %xmm7, %xmm11              # 0.5 * minp in xmm11 (xmm7 = minp)
    # Compare xmm12 (gradp) >= xmm11 (0.5*minp)
    # Use comisd
    comisd  %xmm11, %xmm12
    jae     .Lcond1_true_
    # If gradp < 0.5*minp, condition fails, shock[i] = 0
    movq    $0, (%r13,%r12,8)
    jmp     .Lnext_iter
.Lcond1_true_:

    # Condition 2: -(0.1 * minc) >= divv
    # 0.1 constant: 0x3FB999999999999A
    movq    $0x3FB999999999999A, %xmm11
    mulsd   %xmm8, %xmm11              # 0.1 * minc in xmm11 (xmm8 = minc)
    # Negate: 
    xorpd   %xmm11, %xmm11             # -0.1*minc in xmm11
    # Compare: -0.1*minc >= divv (xmm10)
    comisd  %xmm10, %xmm11
    jae     .Lcond2_true_
    movq    $0, (%r13,%r12,8)
    jmp     .Lnext_iter
.Lcond2_true_:
    movq    $1, (%r13,%r12,8)

.Lnext_iter:
    addq    $1, %r12
.Lcheck_done:
    cmpq    %r15, %r12
    jl      .Louter_loop

    # Epilogue
    addq    $32, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
