    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

    # System V x86-64 calling convention:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rcx = shock (long *)

    # Enum values:
    # DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6

    # Q(i, v) = q[7 * ((i) + 1) + v]
    # Byte offset = 8 * (7*(i+1) + v)

spark_shockdetect:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12     # r12 = n
    movq %rsi, %r13     # r13 = q
    movq %rcx, %r14     # r14 = shock
    # xmm0 = tiny, save to xmm15
    movsd %xmm0, %xmm15  # xmm15 = tiny

    # Load constants
    # We'll use rip-relative addressing for .rodata constants
    # 0.5 = 0x3FE0000000000000
    # 0.1 = 0x3FB999999999999A
    # -0.1 = 0xBFB999999999999A
    # DBL_MAX = 0x7FEFFFFFFFFFFFFF
    # abs mask = 0x7FFFFFFFFFFFFFFF

    # Loop variable
    xorq %rbx, %rbx     # rbx = i = 0

.Lloop:
    cmpq %r12, %rbx
    jge .Lend

    # For cell i, we need to find minp and minc over ii = i-1, i, i+1
    # Initialize minp = DBL_MAX, minc = DBL_MAX
    movsd .LDLDBLMAX(%rip), %xmm1   # xmm1 = minp = DBL_MAX
    movsd .LDLDBLMAX(%rip), %xmm2   # xmm2 = minc = DBL_MAX

    # Inner loop: ii from i-1 to i+1
    movq %rbx, %r15
    subq $1, %r15       # r15 = ii = i-1

.Linner:
    # Compute base offset for cell ii: base = 8 * 7 * (ii + 1)
    # Then:
    #   PRES = base + 8*4 = base + 32
    #   DENS = base + 8*0 = base
    #   GAMC = base + 8*5 = base + 40

    # Compute 7*(ii+1)
    movq %r15, %rax
    addq $1, %rax       # rax = ii+1
    imulq $7, %rax      # rax = 7*(ii+1)
    shlq $3, %rax       # rax = 8 * 7 * (ii+1) = byte base offset

    # Load DENS, PRES, GAMC
    movsd (%r13,%rax), %xmm3         # xmm3 = DENS = q[base]
    movsd 32(%r13,%rax), %xmm4       # xmm4 = PRES = q[base+32]
    movsd 40(%r13,%rax), %xmm5       # xmm5 = GAMC = q[base+40]

    # Compute sound speed: c = sqrt(gamma * pres / max(dens, tiny))
    # max(dens, tiny): if dens > tiny, use dens; else use tiny
    # Compare xmm3 (dens) with xmm15 (tiny)
    movsd %xmm3, %xmm6
    ucomisd %xmm15, %xmm6
    ja .Ldens_gt_tiny
    # dens <= tiny, use tiny
    movsd %xmm15, %xmm6
    .Ldens_gt_tiny:
    # xmm6 = max(dens, tiny)

    # Compute gamma * pres
    mulsd %xmm4, %xmm5    # xmm5 = gamma * pres
    # Divide by max(dens, tiny)
    divsd %xmm6, %xmm5    # xmm5 = gamma * pres / max(dens, tiny)
    # sqrt
    sqrtsd %xmm5, %xmm5   # xmm5 = c

    # Update minp = min(minp, p) where p = PRES = xmm4
    ucomisd %xmm4, %xmm1
    jb .Lupdate_minp
    .Lupdate_minp:
    # If xmm1 (minp) >= xmm4 (p), update
    # Actually: if p < minp, then minp = p
    # ucomisd xmm4, xmm1 sets flags based on xmm4 - xmm1
    # We want: if xmm4 < xmm1, set minp = xmm4
    # Let me redo this comparison
    # Actually the above is wrong. Let me fix.

    # Let me redo the min update properly:
    # We want minp = min(minp, p)
    # Compare p (xmm4) with minp (xmm1)
    # If p < minp, then minp = p
    # ucomisd xmm4, xmm1: compares xmm4 - xmm1
    # If xmm4 < xmm1, CF=0, ZF=0, PF=0 (or ZF=0 for <)
    # Actually for ucomisd: CF=1 if xmm4 < xmm1 (unordered or less)
    # Let me use: if xmm4 < xmm1, update

    # I already did the comparison but with wrong logic. Let me just reload and do it correctly.
    # This is getting messy. Let me restructure.

    # Actually, let me just use a simpler approach with conditional moves.
    # But first, I messed up the flow. Let me restart the inner loop logic.

    # This is getting too complex with inline fixes. Let me write the complete solution from scratch properly.

    # For now, let me just continue with what I have and fix the min logic:
    # I'll compare properly

    # minp update:
    # Current minp is in xmm1, current p is in xmm4
    # If p < minp, set minp = p
    ucomisd %xmm4, %xmm1
    jb .Lskip_minp
    movsd %xmm4, %xmm1
    .Lskip_minp:

    # minc update:
    # Current minc is in xmm2, current c is in xmm5
    # If c < minc, set minc = c
    ucomisd %xmm5, %xmm2
    jb .Lskip_minc
    movsd %xmm5, %xmm2
    .Lskip_minc:

    # Next ii
    addq $1, %r15
    # Check if ii <= i+1
    movq %rbx, %rax
    addq $1, %rax       # rax = i+1
    cmpq %rax, %r15
    jle .Linner

    # Now compute divv and gradp for cell i
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX): cell index = i+1, so (i+1)+1 = i+2
    #   offset = 8 * (7*(i+2) + 1)
    # Q(i-1, VELX): cell index = i-1, so (i-1)+1 = i
    #   offset = 8 * (7*i + 1)

    # Load Q(i+1, VELX)
    movq %rbx, %rax
    addq $2, %rax       # rax = i+2
    imulq $7, %rax      # rax = 7*(i+2)
    addq $1, %rax       # rax = 7*(i+2)+1
    shlq $3, %rax       # rax = 8 * (7*(i+2)+1)
    movsd (%r13,%rax), %xmm6   # xmm6 = Q(i+1, VELX)

    # Load Q(i-1, VELX)
    movq %rbx, %rax
    imulq $7, %rax      # rax = 7*i
    addq $1, %rax       # rax = 7*i+1
    shlq $3, %rax       # rax = 8 * (7*i+1)
    movsd (%r13,%rax), %xmm7   # xmm7 = Q(i-1, VELX)

    # divv = 0.5 * (xmm6 - xmm7)
    subsd %xmm7, %xmm6
    mulsd .LDLhalf(%rip), %xmm6  # xmm6 = divv = 0.5 * (velx_right - velx_left)

    # gradp_raw = Q(i+1, PRES) - Q(i-1, PRES)
    # Q(i+1, PRES): offset = 8 * (7*(i+2) + 4)
    # Q(i-1, PRES): offset = 8 * (7*i + 4)

    # Load Q(i+1, PRES)
    movq %rbx, %rax
    addq $2, %rax       # rax = i+2
    imulq $7, %rax      # rax = 7*(i+2)
    addq $4, %rax       # rax = 7*(i+2)+4
    shlq $3, %rax       # rax = 8 * (7*(i+2)+4)
    movsd (%r13,%rax), %xmm8   # xmm8 = Q(i+1, PRES)

    # Load Q(i-1, PRES)
    movq %rbx, %rax
    imulq $7, %rax      # rax = 7*i
    addq $4, %rax       # rax = 7*i+4
    shlq $3, %rax       # rax = 8 * (7*i+4)
    movsd (%r13,%rax), %xmm9   # xmm9 = Q(i-1, PRES)

    # gradp_raw = xmm8 - xmm9
    subsd %xmm9, %xmm8   # xmm8 = pres_right - pres_left

    # gradp = |gradp_raw|
    # Clear the sign bit
    andpd .LDLabsmask(%rip), %xmm8  # xmm8 = |pres_right - pres_left| = gradp

    # Condition 1: gradp >= 0.5 * minp
    # 0.5 * minp
    movsd %xmm1, %xmm10
    mulsd .LDLhalf(%rip), %xmm10   # xmm10 = 0.5 * minp
    # Check if gradp (xmm8) >= xmm10
    ucomisd %xmm10, %xmm8
    jb .Lcond1_fail

    # Condition 2: -(0.1 * minc) >= divv
    # 0.1 * minc
    movsd %xmm2, %xmm11
    mulsd .LDL01(%rip), %xmm11     # xmm11 = 0.1 * minc
    # Negate: xmm11 = -0.1 * minc
    xorpd .LDLsignmask(%rip), %xmm11  # xmm11 = -0.1 * minc
    # Check if xmm11 >= divv (xmm6)
    ucomisd %xmm6, %xmm11
    jb .Lcond2_fail

    # Both conditions true, shock[i] = 1
    movq $1, (%r14,%rbx,8)
    jmp .Lnext
    .Lcond1_fail:
    .Lcond2_fail:
    # shock[i] = 0
    movq $0, (%r14,%rbx,8)

    .Lnext:
    addq $1, %rbx
    jmp .Lloop

    .Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
    .LDLDBLMAX:
        .quad 0x7FEFFFFFFFFFFFFF
    .LDLhalf:
        .quad 0x3FE0000000000000
    .LDL01:
        .quad 0x3FB999999999999A
    .LDLabsmask:
        .quad 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF
    .LDLsignmask:
        .quad 0x8000000000000000
        .quad 0x8000000000000000
        .quad 0x8000000000000000
        .quad 0x8000000000000000

    .size spark_shockdetect, .-spark_shockdetect
