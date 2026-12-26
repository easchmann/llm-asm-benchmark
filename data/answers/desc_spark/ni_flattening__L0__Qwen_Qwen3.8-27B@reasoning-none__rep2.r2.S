    .file   "ni_flattening.S"
    .globl  ni_flattening
    .type   ni_flattening, @function

ni_flattening:
    .cfi_startproc
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    movq    %rsp, %rbp
    .cfi_def_cfa_offset 16

    # %rdi = n, %rsi = q, %rdx = flat
    movq    %rdi, %rbx       # n
    movq    %rsi, %r12       # q pointer
    movq    %rdx, %r13       # flat pointer

    # Preload constants into XMM registers
    # %xmm15: sign mask (both halves for andpd)
    movdqa  .LCsign_mask, %xmm15
    # %xmm14: 1e-99
    movsd   .LC1e99, %xmm14
    # %xmm13: 0.85
    movsd   .LC085, %xmm13
    # %xmm12: 0.10
    movsd   .LC010, %xmm12
    # %xmm11: 1.0
    movsd   .LC10, %xmm11
    # %xmm10: 0.75
    movsd   .LC075, %xmm10
    # %xmm9: 0.50
    movsd   .LC050, %xmm9
    # %xmm8: 0.0
    xorpd   %xmm8, %xmm8

    # r14 = base pointer to cell 0 in q (i.e., &q[7*2] = q+112)
    leaq    112(%r12), %r14

    # counter
    xorq    %rcx, %rcx

    # Loop
.Lloop:
    cmpq    %rcx, %rbx
    jge     .Lend

    # %r14 points to &Q(i, DENS) for current i (stored in %rcx)
    # Offsets:
    # Q(i, v)   = r14 + v*8
    # Q(i+1,v)  = r14 + 56 + v*8
    # Q(i-1,v)  = r14 - 56 + v*8
    # Q(i+2,v)  = r14 + 112 + v*8
    # Q(i-2,v)  = r14 - 112 + v*8
    # PRES=4 (offset 32), VELX=1 (offset 8), GAMC=5 (offset 40)

    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    movsd   32+56(%r14), %xmm0       # Q(i+1, PRES)
    subsd   32-56(%r14), %xmm0       # dp
    # Save signed dp for later (for z calculation)
    movapd  %xmm0, %xmm2             # xmm2 = dp (signed)

    # |dp|
    andpd   %xmm15, %xmm0            # xmm0 = |dp|

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd   32+112(%r14), %xmm1      # Q(i+2, PRES)
    subsd   32-112(%r14), %xmm1      # dp2
    # |dp2|
    andpd   %xmm15, %xmm1            # xmm1 = |dp2|

    # denom = |dp2| > 1e-99 ? |dp2| : 1e-99
    # xmm14 = 1e-99, xmm1 = |dp2|
    ucomisd %xmm14, %xmm1
    jbe     .Ldenom_small             # if |dp2| <= 1e-99 or unordered

    # denom = |dp2|
    movapd  %xmm1, %xmm4
    jmp     .Ldenom_done
.Ldenom_small:
    # denom = 1e-99
    movapd  %xmm14, %xmm4
.Ldenom_done:
    # xmm4 = denom

    # b = |dp| / denom
    # xmm0 = |dp|
    divsd   %xmm4, %xmm0             # xmm0 = b

    # z = |dp| / (Q(i, GAMC) * Q(i, PRES))
    # Note: the C code uses dp (signed) for the first line but then takes abs.
    # Wait, let's re-read the C code carefully.
    # double z = dp / (Q(i, GAMC) * Q(i, PRES));
    # BUT dp was already assigned to be |dp| in the line: dp = dp < 0 ? -dp : dp;
    # So z uses the absolute value of the original difference.
    
    # We have xmm0 = b (which was |dp| / denom).
    # We need |dp| again for z. We saved signed dp in xmm2.
    movapd  %xmm2, %xmm5
    andpd   %xmm15, %xmm5            # xmm5 = |dp|
    
    # Compute GAMC * PRES
    movsd   40(%r14), %xmm6          # Q(i, GAMC)
    mulsd   32(%r14), %xmm6          # xmm6 = Q(i, GAMC) * Q(i, PRES)
    
    # z = |dp| / (GAMC * PRES)
    divsd   %xmm6, %xmm5             # xmm5 = z

    # a = (0.85 - b) / 0.10
    # xmm0 = b
    movsd   .LC085, %xmm7
    subsd   %xmm0, %xmm7             # xmm7 = 0.85 - b
    divsd   %xmm12, %xmm7            # xmm7 = (0.85 - b) / 0.10 = a_raw

    # Clamp a to [0, 1]
    # a = a < 1.0 ? a : 1.0  -> min(a, 1.0)
    minsd   %xmm11, %xmm7            # xmm7 = min(a_raw, 1.0)
    # a = a > 0.0 ? a : 0.0  -> max(a, 0.0)
    maxsd   %xmm8, %xmm7             # xmm7 = max(min(a_raw, 1.0), 0.0) = clamped a

    # Check if Q(i+1, VELX) < Q(i, VELX)
    movsd   8+56(%r14), %xmm3        # Q(i+1, VELX)
    comisd  8(%r14), %xmm3           # compare Q(i+1,VELX) with Q(i,VELX)
    jae     .Lno_velx_branch         # if Q(i+1,VELX) >= Q(i,VELX), skip update

    # fz = (0.75 - z) / 0.50
    # xmm5 = z
    movsd   .LC075, %xmm6
    subsd   %xmm5, %xmm6             # xmm6 = 0.75 - z
    divsd   %xmm9, %xmm6             # xmm6 = (0.75 - z) / 0.50 = fz_raw

    # fz = fz < 1.0 ? fz : 1.0  -> min(fz, 1.0)
    # Note: The C code only clamps fz to upper bound 1.0. It does NOT clamp to lower bound 0.
    # "fz = fz < 1.0 ? fz : 1.0;"
    minsd   %xmm11, %xmm6            # xmm6 = min(fz_raw, 1.0)

    # f = a > fz ? a : fz  -> max(a, fz)
    # xmm7 = clamped a (in [0,1])
    # xmm6 = min(fz_raw, 1.0)
    maxsd   %xmm7, %xmm6             # xmm6 = max(a, fz_clamped) = f_raw

    # flat[i] = f < 1.0 ? f : 1.0  -> min(f, 1.0)
    # Also, since a >= 0 and fz can be negative, f can be negative?
    # If fz is very negative, max(a, fz) = a (since a >= 0).
    # So f >= 0 is guaranteed if a >= 0.
    # So we just need to clamp to upper bound 1.0.
    minsd   %xmm11, %xmm6            # xmm6 = min(f_raw, 1.0)
    
    # Store
    movsd   %xmm6, (%r13, %rcx, 8)
    jmp     .Lnext

.Lno_velx_branch:
    # f = 1.0
    # flat[i] = min(1.0, 1.0) = 1.0
    movsd   .LC10, (%r13, %rcx, 8)

.Lnext:
    # Advance
    addq    $56, %r14                # next cell
    incq    %rcx
    jmp     .Lloop

.Lend:
    popq    %rbp
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .LCsign_mask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF

    .LC1e99:
    .quad   0x2F5A5A5A5A5A5A5A       # 1e-99

    .LC085:
    .quad   0x3FE5555555555555       # 0.85

    .LC010:
    .quad   0x3FB999999999999A       # 0.10

    .LC10:
    .quad   0x3FF0000000000000       # 1.0

    .LC075:
    .quad   0x3FE8000000000000       # 0.75

    .LC050:
    .quad   0x3FE0000000000000       # 0.50

    .section .note.GNU-stack,"",@progbits
