.section .rodata
.align 16
.LC_m0p1:     .double -0.1
.LC_0p5:      .double 0.5
.LC_abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF  # mask for fabs (clear sign bit)

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Allocate 8-byte spill slot (keeps stack 16-byte aligned: entry rsp=16k+8, -8 -> 16k)
    subq    $8, %rsp

    # Save arguments
    movq    %rdx, %r10               # %r10 = shock (4th arg)
    movsd   %xmm0, %xmm1             # %xmm1 = tiny

    # Load constants
    movsd   .LC_m0p1(%rip), %xmm0    # %xmm0 = -0.1
    movsd   .LC_0p5(%rip), %xmm7     # %xmm7 = 0.5

    # Initialize loop
    movq    %rdi, %rcx               # %rcx = n
    testq   %rcx, %rcx
    jz      .Lend
    xorq    %r9, %r9                 # %r9 = i = 0
    movq    %rsi, %r8                # %r8 = base address of cell -1 (q)

.Lloop:
    # ==== Cell i-1 (base = %r8) ====
    movsd   32(%r8), %xmm2           # PRES_im1 -> minp
    movsd   %xmm2, %xmm6             # save PRES_im1 for gradp
    movsd   0(%r8), %xmm5            # DENS_im1
    movsd   40(%r8), %xmm4           # GAMC_im1
    maxsd   %xmm1, %xmm5             # max(DENS, tiny)
    mulsd   %xmm2, %xmm4             # GAMC * PRES
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4             # sound_im1
    movsd   %xmm4, %xmm3             # minc = sound_im1

    # Spill PRES_im1 to stack (free %xmm6 for later use)
    movsd   %xmm6, (%rsp)

    # ==== Cell i (base = %r8 + 56) ====
    movsd   56(%r8), %xmm5           # DENS_i
    maxsd   %xmm1, %xmm5             # max(DENS, tiny)
    movsd   96(%r8), %xmm4           # GAMC_i
    minsd   88(%r8), %xmm2           # minp = min(minp, PRES_i)
    movsd   88(%r8), %xmm6           # PRES_i -> %xmm6
    mulsd   %xmm6, %xmm4             # GAMC * PRES
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   %xmm4, %xmm3             # minc = min(minc, sound_i)

    # ==== Cell i+1 (base = %r8 + 112) ====
    movsd   112(%r8), %xmm5          # DENS_ip1
    maxsd   %xmm1, %xmm5
    movsd   152(%r8), %xmm4          # GAMC_ip1
    minsd   144(%r8), %xmm2          # minp = min(minp, PRES_ip1)
    movsd   144(%r8), %xmm6          # PRES_ip1
    mulsd   %xmm6, %xmm4
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   %xmm4, %xmm3             # minc = min(minc, sound_ip1)

    # Reload PRES_im1 for gradp
    movsd   (%rsp), %xmm6

    # ==== divv = 0.5 * (VELX_ip1 - VELX_im1) ====
    movsd   8(%r8), %xmm5            # VELX_im1
    movsd   120(%r8), %xmm4          # VELX_ip1
    subsd   %xmm5, %xmm4             # VELX_ip1 - VELX_im1
    mulsd   %xmm7, %xmm4             # *0.5
    movsd   %xmm4, %xmm5             # save divv in %xmm5

    # ==== gradp = 0.5 * (PRES_ip1 - PRES_im1) ====
    movsd   144(%r8), %xmm4          # PRES_ip1
    subsd   %xmm6, %xmm4             # PRES_ip1 - PRES_im1
    mulsd   %xmm7, %xmm4             # *0.5
    andpd   .LC_abs_mask(%rip), %xmm4  # fabs(gradp)

    # ==== cond1: gradp >= 0.5 * minp ====
    mulsd   %xmm7, %xmm2             # %xmm2 = 0.5 * minp
    ucomisd %xmm2, %xmm4             # compare gradp (%xmm4) - 0.5*minp (%xmm2)
    setae   %al                      # %al = 1 if gradp >= 0.5*minp

    # ==== cond2: -0.1 * minc >= divv ====
    movsd   %xmm3, %xmm4             # minc
    mulsd   %xmm0, %xmm4             # %xmm0 = -0.1 -> -0.1 * minc
    ucomisd %xmm5, %xmm4             # compare (-0.1*minc) - divv
    setae   %dl                      # %dl = 1 if -0.1*minc >= divv

    # ==== shock[i] = cond1 && cond2 ====
    andb    %dl, %al
    movzbq  %al, %rax
    movq    %rax, (%r10, %r9, 8)     # store to shock[i]

    # Next iteration
    addq    $56, %r8                 # advance to next cell (7 doubles = 56 bytes)
    incq    %r9
    decq    %rcx
    jnz     .Lloop

.Lend:
    addq    $8, %rsp
    ret

.size spark_shockdetect, .-spark_shockdetect
