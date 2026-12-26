        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        pushq   %rbp
        movq    %rsp, %rbp

        # xmm0 = scale = 0.0, xmm1 = ssq = 0.0
        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1

        # set up vector loop
        movq    %rdi, %r8
        andq    $-8, %r8            # r8 = n & ~7 (multiple of 8)
        jz      .Lscalar

        # constants in ymm registers
        vmovabs $0x7fffffffffffffff, %rax
        vmovq   %rax, %xmm15
        vsqrtpd %ymm0, %ymm0        # dummy to keep ymm0 defined
        vpbroadcastq %xmm15, %ymm15 # ymm15 = abs mask

        vmovsd  .Lcone(%rip), %xmm14
        vmovapd %xmm14, %xmm13
        vmovsd  .Lcone(%rip), %xmm12

.Lvloop:
        vmovupd (%rsi), %ymm2       # ymm2 = x[i..i+7]
        vpand   %ymm15, %ymm2, %ymm2 # ymm2 = abs(x)
        vmulpd  %ymm2, %ymm2, %ymm3 # ymm3 = v^2

        # horizontal max of ymm2 (abs values) into xmm2[0]
        vextractf128 $1, %ymm2, %xmm4   # xmm4 = upper 4
        vmaxpd  %xmm4, %xmm2, %xmm5     # xmm5 = max pairs
        vpermilpd $0x5, %xmm5, %xmm4    # xmm4 = swap adjacent
        vmaxpd  %xmm4, %xmm5, %xmm5     # xmm5[0]=max of lower 4
        movhlps %xmm5, %xmm4            # xmm4[0] = xmm5[1]
        vmaxsd  %xmm4, %xmm5, %xmm2     # xmm2[0] = max abs in vector

        # horizontal sum of ymm3 (squares) into xmm3[0]
        vextractf128 $1, %ymm3, %xmm4   # xmm4 = upper 4
        vaddpd  %xmm4, %xmm3, %xmm5     # xmm5 = sum pairs
        vpermilpd $0x5, %xmm5, %xmm4    # xmm4 = swap adjacent
        vaddpd  %xmm4, %xmm5, %xmm5     # xmm5[0]=sum of lower 4
        movhlps %xmm5, %xmm4            # xmm4[0] = xmm5[1]
        addsd   %xmm5, %xmm4            # xmm4[0] = total sum in vector
        movsd   %xmm4, %xmm3            # xmm3[0] = s (sum of squares)

        # Now update scale/ssq:
        # xmm2[0] = m (max abs in this vector)
        # xmm3[0] = s (sum of squares in this vector)
        # if (scale < m) then:
        #     ssq = 1 + ssq*(scale/m)^2
        #     scale = m
        # else:
        #     if (scale == 0) { scale = m; ssq = 0; }   // only if m==0
        #     else if (scale > 0) ssq += (m/scale)^2 * (s/m^2)

        ucomisd %xmm0, %xmm2           # compare m vs scale
        jb      .Ladd                  # if m < scale -> accumulate
        # m >= scale
        je      .Lm_eq_scale           # if m == scale
        # m > scale
        # scale < m
        # if m == 0 -> nothing (shouldn't happen)
        ucomisd %xmm0, %xmm0           # check scale==0? (PF set if NaN, always not here)
        movsd   .Lcone(%rip), %xmm4
        ucomisd %xmm4, %xmm2           # is m == 1? (dummy, we don't need it)
        # Just do: ssq = 1 + ssq*(scale/m)^2 ; scale = m
        movapd  %xmm0, %xmm5           # xmm5 = scale
        divsd   %xmm2, %xmm5           # xmm5 = scale/m
        mulsd   %xmm5, %xmm5           # xmm5 = (scale/m)^2
        mulsd   %xmm5, %xmm1           # xmm1 = ssq*(scale/m)^2
        addsd   .Lcone(%rip), %xmm1    # xmm1 = 1 + ...
        movapd  %xmm2, %xmm0           # scale = m
        jmp     .Lvcont

.Lm_eq_scale:
        # m == scale (same value)
        # ssq += s/m^2 = s/(scale^2)
        # note: (m/scale)^2 * (s/m^2) = 1 * (s/m^2) = s/m^2
        # equivalently: ssq += (s) / (scale*scale)
        mulsd   %xmm0, %xmm0           # xmm0 = scale^2
        movapd  %xmm3, %xmm5           # xmm5 = s
        divsd   %xmm0, %xmm5           # xmm5 = s/scale^2
        addsd   %xmm5, %xmm1           # ssq += s/scale^2
        sqrtsd  %xmm0, %xmm0           # xmm0 = sqrt(scale^2) = scale (restored)
        jmp     .Lvcont

.Ladd:
        # m < scale (or m == n?)
        # Compare m with 0 first to check if this is the very first vector
        # But scale might still be 0 if all values seen so far are 0.
        # If scale == 0, then m must also be 0 (since m < scale = 0 impossible except m=0 which is =)
        # Actually if m==0 and scale==0, we can skip.
        # General formula: ssq += (m/scale)^2 * (s/m^2)
        # But if m==0, s must be 0, so ssq += 0.

        # Check if m == 0
        ucomisd %xmm2, %xmm2           # checks for NaN? but m>=0 here
        xorpd   %xmm5, %xmm5           # xmm5 = 0
        ucomisd %xmm5, %xmm2           # m vs 0
        je      .Lvcont                # if m==0, nothing to add
        # m > 0
        # scale > m > 0
        movapd  %xmm2, %xmm5           # xmm5 = m
        divsd   %xmm0, %xmm5           # xmm5 = m/scale
        mulsd   %xmm5, %xmm5           # xmm5 = (m/scale)^2
        movapd  %xmm3, %xmm4           # xmm4 = s
        divsd   %xmm2, %xmm4           # xmm4 = s/m
        divsd   %xmm2, %xmm4           # xmm4 = s/m^2
        mulsd   %xmm5, %xmm4           # xmm4 = (m/scale)^2 * (s/m^2)
        addsd   %xmm4, %xmm1           # ssq += ...
        jmp     .Lvcont

.Lvcont:
        addq    $8, %rsi
        subq    $8, %r8
        jnz     .Lvloop

.Lscalar:
        movq    %rdi, %r9
        andq    $7, %r9
        movq    %rsi, %r10            # current pointer

        testq   %r9, %r9
        jz      .Lfinish

.Lsloop:
        movsd   (%r10), %xmm2         # load x[i]
        addq    $8, %r10

        movabs  $0x7fffffffffffffff, %rax
        movq    %rax, %xmm3
        andpd   %xmm3, %xmm2          # xmm2 = abs(x[i]) = v

        # if (scale == 0 || scale < v):
        ucomisd %xmm2, %xmm0          # compare scale vs v
        jb      .Lscale_lt_v          # if scale < v
        je      .Lscale_eq_v          # if scale == v
        # scale > v
        xorpd   %xmm5, %xmm5
        ucomisd %xmm5, %xmm2          # v vs 0
        je      .Lcont_s              # if v==0, nothing
        # ssq += (v/scale)^2
        movapd  %xmm2, %xmm3
        divsd   %xmm0, %xmm3          # v/scale
        mulsd   %xmm3, %xmm3          # (v/scale)^2
        addsd   %xmm3, %xmm1
        jmp     .Lcont_s

.Lscale_eq_v:
        # scale == v (and v >= 0)
        # ssq += 1
        addsd   .Lcone(%rip), %xmm1
        jmp     .Lcont_s

.Lscale_lt_v:
        # scale < v
        # check if scale == 0
        xorpd   %xmm5, %xmm5
        ucomisd %xmm5, %xmm0
        je      .Lscale_zero          # if scale == 0
        # scale > 0
        # ssq = 1 + ssq*(scale/v)^2
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3          # scale/v
        mulsd   %xmm3, %xmm3          # (scale/v)^2
        mulsd   %xmm3, %xmm1          # ssq*(scale/v)^2
        addsd   .Lcone(%rip), %xmm1   # + 1
        movapd  %xmm2, %xmm0          # scale = v
        jmp     .Lcont_s

.Lscale_zero:
        # scale == 0, v > 0
        movapd  %xmm2, %xmm0          # scale = v
        movsd   .Lcone(%rip), %xmm1   # ssq = 1
        jmp     .Lcont_s

.Lcont_s:
        decq    %r9
        jnz     .Lsloop

.Lfinish:
        # result = scale * sqrt(ssq)
        sqrtsd  %xmm1, %xmm2
        mulsd   %xmm2, %xmm0

        popq    %rbp
        ret

        .size   nrm2, .-nrm2

        .section .rodata
        .align 8
.Lcone:
        .double 1.0
