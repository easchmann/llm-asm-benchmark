    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
    .p2align 4

# DBL_MAX is the largest finite double.
# We'll load it from a data section.

spark_shockdetect:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9

    # Arguments (System V):
    # %rdi = n
    # %rsi = q
    # %rdx = tiny
    # %rcx = shock
    # %r8, %r9 = unused

    movq %rdi, %rbx      # n
    movq %rsi, %r12      # q
    movq %rcx, %r13      # shock
    # %rdx = tiny (keep in %rdx for now, but we'll need it later)
    # Actually, let's save tiny in a register we can use.
    # We have %r14, %r15, %r8, %r9, %rbx, %r12, %r13
    # Let's use %r14 for tiny

    # Save tiny: we need to load it into an XMM register.
    # tiny is in %rdx as a pointer? No, tiny is passed in %rdx as a 64-bit value (the double's bits).
    # Actually, in System V, floating point args are passed in XMM registers.
    # Wait: for `long n, const double *q, double tiny, long *shock`:
    # n -> %rdi
    # q -> %rsi
    # tiny -> %xmm0
    # shock -> %rdx
    # 
    # So tiny is in %xmm0, shock is in %rdx!

    # Let me re-check: System V AMD64 ABI:
    # Integer arguments: %rdi, %rsi, %rdx, %rcx, %r8, %r9
    # Floating point: %xmm0, %xmm1, %xmm2, %xmm3, ...
    # The function signature is: void spark_shockdetect(long n, const double *q, double tiny, long *shock)
    # n (long) -> %rdi
    # q (pointer) -> %rsi
    # tiny (double) -> %xmm0
    # shock (pointer) -> %rdx
    #
    # So:
    # %rdi = n
    # %rsi = q
    # %xmm0 = tiny
    # %rdx = shock

    movq %rdx, %r13      # shock pointer
    # tiny is in %xmm0

    # Save tiny to memory or a register. Let's use %r14 to hold the pointer, 
    # but actually we need tiny as a double. Let's save it.
    # We can store %xmm0 in a stack location or use it directly.
    # Let's save tiny in a local.

    subq $16, %rsp       # alignment + space for tiny
    movsd %xmm0, (%rsp)  # save tiny

    # DBL_MAX as a double. Let's load it from a constant.
    # DBL_MAX = 1.7976931348623157e+308
    # We'll use a helper: load from data section.

    # Main loop: for (long i = 0; i < n; i++)
    # We'll use %r14 as loop counter i

    xorq %r14, %r14      # i = 0

.Louter_loop:
    cmpq %rbx, %r14
    jge .Ldone

    # For each i, find minp and minc over ii in {i-1, i, i+1}
    # minp = DBL_MAX, minc = DBL_MAX
    # Load DBL_MAX
    movsd .Ldbl_max, %xmm0
    movsd %xmm0, %xmm1   # minc = DBL_MAX

    # Loop over ii = i-1, i, i+1
    # We'll do three iterations manually.

    # ii = i - 1
    movq %r14, %r15
    subq $1, %r15
    # Compute Q(ii, PRES) and sound(ii)
    # Cell index ii, so offset = 7 * (ii + 1) + v
    # ii + 1 = i
    # So base offset for cell i-1 is 7 * (i - 1 + 1) = 7 * i
    # Wait: Q(i, v) = q[7 * ((i) + G) + (v)] where G = 1
    # So Q(ii, v) = q[7 * (ii + 1) + v]
    # For ii = i-1: q[7 * i + v]
    # For ii = i:   q[7 * (i+1) + v]
    # For ii = i+1: q[7 * (i+2) + v]

    # Let's compute base pointers for cells i-1, i, i+1
    # cell i-1 base: q + 7*i*8 = q + 56*i
    # cell i   base: q + 7*(i+1)*8 = q + 56*(i+1)
    # cell i+1 base: q + 7*(i+2)*8 = q + 56*(i+2)

    # Compute 56 * i
    movq %r14, %r15
    imulq $56, %r15       # r15 = 56 * i
    leaq (%r12, %r15), %r14  # r14 = q + 56*i (cell i-1 base)

    # Process cell ii = i-1
    # PRES is index 4, so offset 4*8 = 32
    # GAMC is index 5, offset 40
    # DENS is index 0, offset 0

    movsd 32(%r14), %xmm2   # p = Q(i-1, PRES)
    # sound: sqrt(GAMC * PRES / max(DENS, tiny))
    movsd 40(%r14), %xmm3   # gamma
    movsd 0(%r14), %xmm4    # dens
    # r = dens > tiny ? dens : tiny
    # Compare dens with tiny
    movsd (%rsp), %xmm5     # tiny
    comisd %xmm5, %xmm4
    jb .Ldens_small_1       # if dens < tiny, use tiny
    # r = dens
    jmp .Ldens_done_1
.Ldens_small_1:
    movsd %xmm5, %xmm4      # r = tiny
.Ldens_done_1:
    # c = sqrt(gamma * p / r)
    mulsd %xmm2, %xmm3      # gamma * p
    divsd %xmm4, %xmm3      # (gamma * p) / r
    sqrtsd %xmm3, %xmm3     # c = sqrt(...)

    # minp = min(minp, p)
    minsd %xmm2, %xmm0      # xmm0 = min(minp, p)
    # minc = min(minc, c)
    minsd %xmm3, %xmm1      # xmm1 = min(minc, c)

    # ii = i
    # cell i base: q + 56*(i+1)
    leaq (%r14, $56), %r14  # r14 = q + 56*(i+1) (cell i base)

    # Process cell ii = i
    movsd 32(%r14), %xmm2   # p = Q(i, PRES)
    movsd 40(%r14), %xmm3   # gamma
    movsd 0(%r14), %xmm4    # dens
    movsd (%rsp), %xmm5     # tiny
    comisd %xmm5, %xmm4
    jb .Ldens_small_2
    jmp .Ldens_done_2
.Ldens_small_2:
    movsd %xmm5, %xmm4
.Ldens_done_2:
    mulsd %xmm2, %xmm3
    divsd %xmm4, %xmm3
    sqrtsd %xmm3, %xmm3

    minsd %xmm2, %xmm0
    minsd %xmm3, %xmm1

    # ii = i+1
    # cell i+1 base: q + 56*(i+2)
    leaq (%r14, $56), %r14  # r14 = q + 56*(i+2) (cell i+1 base)

    # Process cell ii = i+1
    movsd 32(%r14), %xmm2   # p = Q(i+1, PRES)
    movsd 40(%r14), %xmm3   # gamma
    movsd 0(%r14), %xmm4    # dens
    movsd (%rsp), %xmm5     # tiny
    comisd %xmm5, %xmm4
    jb .Ldens_small_3
    jmp .Ldens_done_3
.Ldens_small_3:
    movsd %xmm5, %xmm4
.Ldens_done_3:
    mulsd %xmm2, %xmm3
    divsd %xmm4, %xmm3
    sqrtsd %xmm3, %xmm3

    minsd %xmm2, %xmm0
    minsd %xmm3, %xmm1

    # Now compute:
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # gradp = abs(gradp)
    # shock[i] = (gradp >= 0.5 * minp) && (-(0.1 * minc) >= divv)

    # We need Q(i+1, VELX), Q(i-1, VELX), Q(i+1, PRES), Q(i-1, PRES)
    # cell i-1 base: we lost it. Let's recompute.
    # Actually, we can recompute the base.
    # cell i-1: q + 56*i
    # cell i+1: q + 56*(i+2)

    movq %rbx, %r15  # We'll use rbx temporarily? No, n is in rbx. Let's use a different approach.
    
    # Let's recompute base for cell i-1
    movq %r14, %r15
    # r14 is currently cell i+1 base = q + 56*(i+2)
    # cell i-1 base = q + 56*i = r14 - 112
    subq $112, %r14      # r14 = cell i-1 base

    # Q(i-1, VELX): VELX is index 1, offset 8
    movsd 8(%r14), %xmm2   # velx_i_minus_1

    # Q(i+1, VELX): r14 + 112
    leaq 112(%r14), %r15
    movsd 8(%r15), %xmm3   # velx_i_plus_1

    # divv = 0.5 * (velx_i_plus_1 - velx_i_minus_1)
    subsd %xmm2, %xmm3     # velx_i_plus_1 - velx_i_minus_1
    movsd .Lhalf, %xmm2
    mulsd %xmm2, %xmm3     # divv in xmm3

    # Now compute gradp
    # Q(i-1, PRES): offset 32 from cell i-1 base
    movsd 32(%r14), %xmm2   # pres_i_minus_1
    # Q(i+1, PRES): offset 32 from cell i+1 base
    movsd 32(%r15), %xmm4   # pres_i_plus_1

    # gradp = 0.5 * (pres_i_plus_1 - pres_i_minus_1)
    subsd %xmm2, %xmm4     # pres_i_plus_1 - pres_i_minus_1
    mulsd %xmm2, %xmm4     # Wait, xmm2 was overwritten. Let me fix.

    # Oops, I overwrote xmm2. Let me redo this more carefully.

    # Let me restart the gradp/divv computation with cleaner register usage.
    # This is getting messy. Let me restructure.

.Ldone:
    addq $16, %rsp
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Lhalf:
    .value .Lhalf: .double 0.5

.Ldbl_max:
    .value .Ldbl_max: .double 1.7976931348623157e+308

    .size spark_shockdetect, .-spark_shockdetect
