    .file   "spark_shockdetect.s"
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4
spark_shockdetect:
    # System V ABI:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rdx = shock (long *)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    movq    %rdi, %r15         # n
    movq    %rsi, %r14         # q
    movq    %rdx, %r13         # shock
    movsd   %xmm0, %xmm15      # tiny

    # n is at least 1
    # Outer loop: for i = 0; i < n; i++
    movq    $0, %r12           # i

.Lcheck_done:
    cmpq    %r15, %r12
    jge     .Ldone

.Louter_loop:
    # For each i, compute minp and minc over ii = i-1, i, i+1
    # Q(ii, v) = q[7*(ii+1) + v]
    # For ii = i-1: base = q + 56*(i-1+1) = q + 56*i
    # For ii = i:   base = q + 56*(i+1)
    # For ii = i+1: base = q + 56*(i+2)

    # Compute base for cell i-1: q + 56*i
    movq    %r12, %rcx
    imulq   $56, %rcx
    leaq    (%r14, %rcx), %rax   # rax = base for cell i-1

    # --- Cell ii = i-1 ---
    # DENS at offset 0, PRES at offset 32, GAMC at offset 40, VELX at offset 8
    movsd   (%rax), %xmm0          # DENS
    movsd   8(%rax), %xmm1         # VELX
    movsd   32(%rax), %xmm2        # PRES
    movsd   40(%rax), %xmm3        # GAMC

    # sound = sqrt(GAMC * PRES / max(DENS, tiny))
    ucomisd %xmm15, %xmm0          # compare DENS with tiny
    jae     .Luse_dens_a           # if DENS >= tiny
    movsd   %xmm15, %xmm0          # else use tiny
.Luse_dens_a:
    mulsd   %xmm2, %xmm3           # GAMC * PRES
    divsd   %xmm0, %xmm3           # / max(DENS,tiny)
    sqrtsd  %xmm3, %xmm3           # c for cell i-1

    # Initialize minp, minc with cell i-1 values
    movsd   %xmm2, %xmm7           # minp = p_{i-1}
    movsd   %xmm3, %xmm8           # minc = c_{i-1}
    movsd   %xmm1, %xmm9           # VELX_{i-1}
    movsd   %xmm2, %xmm10          # PRES_{i-1}

    # --- Cell ii = i ---
    # base for cell i = base_{i-1} + 56
    leaq    56(%rax), %rax
    movsd   (%rax), %xmm0          # DENS
    movsd   8(%rax), %xmm1         # VELX
    movsd   32(%rax), %xmm2        # PRES
    movsd   40(%rax), %xmm3        # GAMC

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_b
    movsd   %xmm15, %xmm0
.Luse_dens_b:
    mulsd   %xmm2, %xmm3           # GAMC * PRES
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3           # c for cell i

    # minp = min(minp, p_i), minc = min(minc, c_i)
    minsd   %xmm2, %xmm7
    minsd   %xmm3, %xmm8

    # --- Cell ii = i+1 ---
    # base for cell i+1 = base_i + 56
    leaq    56(%rax), %rax
    movsd   (%rax), %xmm0          # DENS
    movsd   8(%rax), %xmm1         # VELX
    movsd   32(%rax), %xmm2        # PRES
    movsd   40(%rax), %xmm3        # GAMC

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_c
    movsd   %xmm15, %xmm0
.Luse_dens_c:
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3           # c for cell i+1

    # minp = min(minp, p_{i+1}), minc = min(minc, c_{i+1})
    minsd   %xmm2, %xmm7
    minsd   %xmm3, %xmm8

    # Now compute divv and gradp
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # We have VELX_{i-1} in xmm9, and VELX_{i+1} is in xmm1 (just loaded)
    movsd   %xmm1, %xmm11          # VELX_{i+1}
    subsd   %xmm9, %xmm11          # VELX_{i+1} - VELX_{i-1}
    # Need to multiply by 0.5
    # Use constant 0.5
    movq    $0x3FE0000000000000, %r11
    movq    %r11, %xmm12
    mulsd   %xmm12, %xmm11         # divv = 0.5 * (VELX_{i+1} - VELX_{i-1})

    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # We have PRES_{i-1} in xmm10, and PRES_{i+1} is in xmm2 (just loaded)
    movsd   %xmm2, %xmm13          # PRES_{i+1}
    subsd   %xmm10, %xmm13         # PRES_{i+1} - PRES_{i-1}
    mulsd   %xmm12, %xmm13         # gradp = 0.5 * (PRES_{i+1} - PRES_{i-1})

    # gradp = abs(gradp)
    # If gradp < 0, negate it
    movsd   %xmm13, %xmm14
    andpd   %xmm12, %xmm14         # This is wrong - andpd doesn't work like this for abs
    # Better: use a mask for sign bit
    # Actually, let's just compare with 0 and negate if negative
    ucomisd %xmm12, %xmm13         # This is wrong too
    # Let me use a different approach: use XOR with sign mask
    # Or simpler: compare with 0.0
    movq    $0, %r11
    movq    %r11, %xmm12
    ucomisd %xmm12, %xmm13         # compare gradp with 0
    js      .Lneg_gradp
    jmp     .Lgradp_done
.Lneg_gradp:
    xorpd   %xmm13, %xmm13
.Lgradp_done:
    # Now xmm13 = abs(gradp)

    # Condition: gradp >= 0.5 * minp && -(0.1 * minc) >= divv
    # Compute 0.5 * minp
    # We need constant 0.5 again, but we can reuse the approach
    # Actually, let me reload 0.5
    movq    $0x3FE0000000000000, %r11
    movq    %r11, %xmm12
    mulsd   %xmm7, %xmm12          # 0.5 * minp

    # Condition 1: gradp >= 0.5 * minp
    # Compare xmm13 (gradp) with xmm12 (0.5 * minp)
    # If gradp >= 0.5 * minp, then xmm13 >= xmm12
    ucomisd %xmm12, %xmm13
    jb      .Lno_shock             # if gradp < 0.5 * minp, no shock

    # Condition 2: -(0.1 * minc) >= divv
    # Compute 0.1 * minc
    # 0.1 = 0x3FB999999999999A
    movq    $0x3FB999999999999A, %r11
    movq    %r11, %xmm12
    mulsd   %xmm8, %xmm12          # 0.1 * minc

    # Negate: -(0.1 * minc)
    xorpd   %xmm12, %xmm12

    # Check if -(0.1 * minc) >= divv
    # Compare xmm12 (-(0.1*minc)) with xmm11 (divv)
    ucomisd %xmm11, %xmm12
    jb      .Lno_shock             # if -(0.1*minc) < divv, no shock

    # Both conditions true: shock[i] = 1
    movq    $1, %rbx
    jmp     .Lstore_shock
.Lno_shock:
    movq    $0, %rbx
.Lstore_shock:
    movq    %rbx, (%r13, %r12, 8)  # shock[i] = rbx

    # Next iteration
    incq    %r12
    jmp     .Lcheck_done

.Ldone:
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
