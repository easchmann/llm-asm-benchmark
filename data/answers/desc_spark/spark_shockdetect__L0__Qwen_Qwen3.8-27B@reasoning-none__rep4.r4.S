    .file   "spark_shockdetect.s"
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4

# Constants
.LLC_0p5:
    .quad   0x3FE0000000000000   # 0.5
.LLC_0p1:
    .quad   0x3FB999999999999A   # 0.1
.LLC_0:
    .quad   0                    # 0.0
.LLC_sign_mask:
    .quad   0x8000000000000000   # sign bit mask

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

    movq    %rdi, %r15         # n
    movq    %rsi, %r14         # q
    movsd   %xmm0, %xmm15      # tiny
    movq    %rdx, %r13         # shock

    # n is at least 1
    # Outer loop: for i = 0; i < n; i++
    movq    $0, %r12           # i

.Lcheck_done:
    cmpq    %r15, %r12
    jge     .Ldone

.Louter_loop:
    # For each i, compute minp and minc over ii = i-1, i, i+1
    # Q(ii, v) = q[7*(ii+1) + v]
    # For ii = i-1: offset = 7*((i-1)+1)*8 = 56*i
    # For ii = i:   offset = 7*(i+1)*8 = 56*i + 56
    # For ii = i+1: offset = 7*(i+2)*8 = 56*i + 112

    # Compute base pointer for cell i-1: q + 56*i
    movq    %r12, %rcx
    imulq   $56, %rcx
    leaq    (%r14, %rcx), %rax   # rax = q + 56*i (start of cell i-1's data)

    # We need to process 3 cells. Let's load all needed values.
    # Cell i-1 is at rax
    # Cell i   is at rax+56
    # Cell i+1 is at rax+112

    # --- Process cell i-1 ---
    movsd   (%rax), %xmm0          # DENS_{i-1}
    movsd   8(%rax), %xmm1         # VELX_{i-1}
    movsd   32(%rax), %xmm2        # PRES_{i-1}
    movsd   40(%rax), %xmm3        # GAMC_{i-1}

    # Compute sound speed for cell i-1
    # c = sqrt(GAMC * PRES / max(DENS, tiny))
    ucomisd %xmm15, %xmm0          # compare DENS with tiny
    jae     .Luse_dens_a
    movsd   %xmm15, %xmm0
.Luse_dens_a:
    mulsd   %xmm2, %xmm3           # GAMC * PRES
    divsd   %xmm0, %xmm3           # / max(DENS,tiny)
    sqrtsd  %xmm3, %xmm3           # c_{i-1}

    # Initialize minp, minc
    movsd   %xmm2, %xmm7           # minp = PRES_{i-1}
    movsd   %xmm3, %xmm8           # minc = c_{i-1}
    movsd   %xmm1, %xmm9           # save VELX_{i-1}
    movsd   %xmm2, %xmm10          # save PRES_{i-1}

    # --- Process cell i ---
    # base = rax + 56
    leaq    56(%rax), %rax
    movsd   (%rax), %xmm0          # DENS_i
    movsd   8(%rax), %xmm1         # VELX_i (not needed for divv/gradp, but let's load anyway if needed... actually we only need VELX and PRES for i+1 and i-1)
    movsd   32(%rax), %xmm2        # PRES_i
    movsd   40(%rax), %xmm3        # GAMC_i

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_b
    movsd   %xmm15, %xmm0
.Luse_dens_b:
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3           # c_i

    # Update min
    minsd   %xmm2, %xmm7           # minp = min(minp, PRES_i)
    minsd   %xmm3, %xmm8           # minc = min(minc, c_i)

    # --- Process cell i+1 ---
    # base = rax + 56
    leaq    56(%rax), %rax
    movsd   (%rax), %xmm0          # DENS_{i+1}
    movsd   8(%rax), %xmm1         # VELX_{i+1}
    movsd   32(%rax), %xmm2        # PRES_{i+1}
    movsd   40(%rax), %xmm3        # GAMC_{i+1}

    ucomisd %xmm15, %xmm0
    jae     .Luse_dens_c
    movsd   %xmm15, %xmm0
.Luse_dens_c:
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3           # c_{i+1}

    # Update min
    minsd   %xmm2, %xmm7           # minp = min(minp, PRES_{i+1})
    minsd   %xmm3, %xmm8           # minc = min(minc, c_{i+1})

    # Now we have:
    # xmm7 = minp
    # xmm8 = minc
    # xmm9 = VELX_{i-1}
    # xmm1 = VELX_{i+1} (just loaded)
    # xmm10 = PRES_{i-1}
    # xmm2 = PRES_{i+1} (just loaded)

    # divv = 0.5 * (VELX_{i+1} - VELX_{i-1})
    # gradp = abs(0.5 * (PRES_{i+1} - PRES_{i-1}))

    # Compute divv
    movsd   %xmm1, %xmm11          # xmm11 = VELX_{i+1}
    subsd   %xmm9, %xmm11          # xmm11 = VELX_{i+1} - VELX_{i-1}
    movsd   .LC_0p5(%rip), %xmm12  # xmm12 = 0.5
    mulsd   %xmm12, %xmm11         # xmm11 = divv

    # Compute gradp
    movsd   %xmm2, %xmm13          # xmm13 = PRES_{i+1}
    subsd   %xmm10, %xmm13         # xmm13 = PRES_{i+1} - PRES_{i-1}
    # xmm12 still has 0.5
    mulsd   %xmm12, %xmm13         # xmm13 = 0.5 * (PRES_{i+1} - PRES_{i-1})
    
    # abs(gradp)
    # Mask off sign bit
    movsd   %xmm13, %xmm14
    movd    $0x8000000000000000, %xmm14  # sign mask
    andpd   %xmm14, %xmm13         # xmm13 = abs(gradp)

    # Condition: gradp >= 0.5 * minp && -(0.1 * minc) >= divv

    # Compute 0.5 * minp
    # We need 0.5 * minp. xmm12 is 0.5.
    movsd   %xmm7, %xmm14          # xmm14 = minp
    mulsd   %xmm12, %xmm14         # xmm14 = 0.5 * minp

    # Check if gradp (xmm13) >= 0.5*minp (xmm14)
    ucomisd %xmm14, %xmm13
    jb      .Lno_shock             # if gradp < 0.5*minp, condition fails

    # Compute 0.1 * minc
    movsd   .LC_0p1(%rip), %xmm14  # xmm14 = 0.1
    movsd   %xmm8, %xmm15          # xmm15 = minc
    mulsd   %xmm14, %xmm15         # xmm15 = 0.1 * minc
    # Negate it
    xorpd   %xmm15, %xmm15         # xmm15 = -0.1 * minc

    # Check if -(0.1*minc) (xmm15) >= divv (xmm11)
    ucomisd %xmm11, %xmm15
    jb      .Lno_shock             # if -0.1*minc < divv, condition fails

    # Both conditions true
    movl    $1, %ebx               # shock[i] = 1
    jmp     .Lstore_shock
.Lno_shock:
    movl    $0, %ebx               # shock[i] = 0

.Lstore_shock:
    movl    %ebx, (%r13, %r12, 8)  # shock[i] = ebx (as long)

    # Next iteration
    incq    %r12
    jmp     .Lcheck_done

.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
