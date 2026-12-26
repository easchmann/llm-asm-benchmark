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

    pushq   %r15
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r15, 8
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r14, 8
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r13, 8
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r12, 8
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbx, 8

    # %rdi = n, %rsi = q, %rdx = flat
    movq    %rdi, %rbx       # n
    movq    %rsi, %r12       # q pointer
    movq    %rdx, %r13       # flat pointer

    # Constants preloaded
    # %xmm15: sign mask (both halves)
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
    # Save dp for later (for z)
    movapd  %xmm0, %xmm2             # xmm2 = dp (for z)
    # |dp|
    andpd   %xmm15, %xmm0            # xmm0 = |dp|

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd   32+112(%r14), %xmm1      # Q(i+2, PRES)
    subsd   32-112(%r14), %xmm1      # dp2
    # |dp2|
    movapd  %xmm1, %xmm3
    andpd   %xmm15, %xmm3            # xmm3 = |dp2|

    # denom = |dp2| > 1e-99 ? |dp2| : 1e-99
    # xmm14 = 1e-99
    ucomisd %xmm14, %xmm3
    ja      .Ldenom_ok               # if |dp2| > 1e-99 (and ordered)
    # Otherwise denom = 1e-99
    movsd   .LC1e99, %xmm4
    jmp     .Ldenom_done
.Ldenom_ok:
    movapd  %xmm3, %xmm4
.Ldenom_done:
    # xmm4 = denom

    # b = |dp| / denom
    # xmm0 = |dp|
    divsd   %xmm4, %xmm0             # xmm0 = b

    # z = |dp| / (Q(i, GAMC) * Q(i, PRES))
    # xmm2 = dp (signed), need |dp| again
    movapd  %xmm2, %xmm5
    andpd   %xmm15, %xmm5            # xmm5 = |dp|
    # GAMC * PRES
    movsd   40(%r14), %xmm6          # Q(i, GAMC)
    mulsd   32(%r14), %xmm6          # Q(i, GAMC) * Q(i, PRES)
    divsd   %xmm6, %xmm5             # xmm5 = z

    # a = (0.85 - b) / 0.10
    # xmm0 = b, xmm13 = 0.85, xmm12 = 0.10
    movsd   .LC085, %xmm7
    subsd   %xmm0, %xmm7             # xmm7 = 0.85 - b
    divsd   %xmm12, %xmm7            # xmm7 = (0.85 - b) / 0.10 = a (before clamping)

    # Clamp a to [0, 1]
    # a = min(a, 1.0)
    minsd   %xmm11, %xmm7            # xmm7 = min(a, 1.0)
    # a = max(a, 0.0)
    maxsd   %xmm8, %xmm7             # xmm7 = max(a, 0.0) = clamped a

    # f = 1.0 initially
    movsd   .LC10, %xmm1             # xmm1 = f = 1.0

    # Check if Q(i+1, VELX) < Q(i, VELX)
    movsd   8+56(%r14), %xmm3        # Q(i+1, VELX)
    comisd  8(%r14), %xmm3           # compare Q(i+1,VELX) with Q(i,VELX)
    jae     .Lno_velx_branch         # if Q(i+1,VELX) >= Q(i,VELX), skip

    # fz = (0.75 - z) / 0.50
    # xmm5 = z, xmm10 = 0.75, xmm9 = 0.50
    movsd   .LC075, %xmm6
    subsd   %xmm5, %xmm6             # xmm6 = 0.75 - z
    divsd   %xmm9, %xmm6             # xmm6 = (0.75 - z) / 0.50 = fz
    # fz = min(fz, 1.0)
    minsd   %xmm11, %xmm6            # xmm6 = min(fz, 1.0)
    # f = max(a, fz)
    # xmm7 = clamped a, xmm6 = clamped fz
    maxsd   %xmm7, %xmm6             # xmm6 = max(a, fz) = f
    movsd   .LC10, %xmm1             # not needed, f is in xmm6
    # Actually we need f to be the result. Let's use xmm6 as f.
    # But we need to clamp f to [0, 1] at the end... actually the code says:
    # flat[i] = f < 1.0 ? f : 1.0
    # And f starts at 1.0, and if we enter the branch, f = max(a, fz) where
    # a is clamped to [0,1] and fz is clamped to <= 1.0.
    # So f <= 1.0 always. But f could be negative? a >= 0, fz could be negative.
    # max(a, fz) where a >= 0, so f >= 0. Good.
    # So final clamp: flat[i] = min(f, 1.0)
    minsd   %xmm11, %xmm6            # xmm6 = min(f, 1.0)
    # Store
    movsd   %xmm6, (%r13, %rcx, 8)
    jmp     .Lnext

.Lno_velx_branch:
    # f = 1.0, clamp to [0,1] (already 1.0)
    minsd   %xmm11, %xmm1            # still 1.0
    movsd   %xmm1, (%r13, %rcx, 8)

.Lnext:
    # Advance
    addq    $56, %r14                # next cell
    incq    %rcx
    jmp     .Lloop

.Lend:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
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
    .cfi_endproc
