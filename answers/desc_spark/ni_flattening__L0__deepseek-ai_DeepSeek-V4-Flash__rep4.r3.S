.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp   # keep stack aligned to 16 bytes

    movq %rdi, %r11       # n
    movq %rsi, %r8        # q
    movq %rdx, %r9        # flat

    # Load constants
    movsd .LC0(%rip), %xmm15   # 1.0
    movsd .LC1(%rip), %xmm14   # 0.85
    movsd .LC2(%rip), %xmm13   # 0.10
    movsd .LC3(%rip), %xmm12   # 0.75
    movsd .LC4(%rip), %xmm11   # 0.50
    movsd .LC5(%rip), %xmm10   # 1e-99

    # Sign mask for absolute value
    movq .Lmask(%rip), %rax
    movq %rax, %xmm8           # xmm8 = sign mask (clear sign bit)

    # Zero register for max with 0
    xorpd %xmm7, %xmm7         # xmm7 = 0.0

    testq %r11, %r11
    jle .Lend

    xorl %r10d, %r10d          # i = 0

.Lloop:
    # ---- Compute dp = |Q(i+1, PRES) - Q(i-1, PRES)| ----
    # Cell i+1: index = i+3, PRES=4 (offset 32)
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax
    movsd 32(%r8,%rax,8), %xmm0   # Q(i+1, PRES)

    # Cell i-1: index = i+1, PRES=4
    movq %r10, %rax
    addq $1, %rax
    imulq $7, %rax
    movsd 32(%r8,%rax,8), %xmm1   # Q(i-1, PRES)
    subsd %xmm1, %xmm0            # dp = Q(i+1) - Q(i-1)
    andpd %xmm8, %xmm0            # |dp|

    # ---- Compute dp2 = |Q(i+2, PRES) - Q(i-2, PRES)| ----
    # Cell i+2: index = i+4, PRES=4
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 32(%r8,%rax,8), %xmm2   # Q(i+2, PRES)

    # Cell i-2: index = i, PRES=4
    movq %r10, %rax
    imulq $7, %rax
    movsd 32(%r8,%rax,8), %xmm3   # Q(i-2, PRES)
    subsd %xmm3, %xmm2            # dp2 = Q(i+2) - Q(i-2)
    andpd %xmm8, %xmm2            # |dp2|

    # b = dp / max(dp2, 1e-99)
    maxsd %xmm10, %xmm2           # max(dp2, 1e-99)
    divsd %xmm2, %xmm0            # b = |dp| / max(|dp2|, 1e-99)
    movapd %xmm0, %xmm9           # save b in xmm9

    # ---- Compute z = dp / (Q(i, GAMC) * Q(i, PRES)) ----
    # Cell i: index = i+2
    movq %r10, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd 40(%r8,%rax,8), %xmm4   # GAMC (offset 40 = 5*8)
    movsd 32(%r8,%rax,8), %xmm5   # PRES (offset 32 = 4*8)
    mulsd %xmm5, %xmm4            # gamma * P
    movapd %xmm0, %xmm6           # copy dp (still in xmm0) to xmm6
    divsd %xmm4, %xmm6            # z = dp / (gamma * P)

    # ---- Compute a = clamp((0.85 - b) / 0.10, 0, 1) ----
    movapd %xmm14, %xmm1          # 0.85
    subsd %xmm9, %xmm1            # 0.85 - b
    divsd %xmm13, %xmm1           # (0.85 - b) / 0.10 = a
    minsd %xmm15, %xmm1           # min(a, 1.0)
    maxsd %xmm7, %xmm1            # max(a, 0.0) -> a is now clamped in xmm1

    # ---- f = 1.0 initially ----
    movapd %xmm15, %xmm0          # f = 1.0

    # ---- Check if Q(i+1, VELX) < Q(i, VELX) ----
    # Cell i+1: index = i+3, VELX=1 (offset 8)
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax
    movsd 8(%r8,%rax,8), %xmm2    # Q(i+1, VELX)

    # Cell i: index = i+2, VELX=1
    movq %r10, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd 8(%r8,%rax,8), %xmm3    # Q(i, VELX)
    comisd %xmm3, %xmm2
    jae .Lno_velocity_change

    # fz = min((0.75 - z) / 0.50, 1.0)
    movapd %xmm12, %xmm4          # 0.75
    subsd %xmm6, %xmm4            # 0.75 - z
    divsd %xmm11, %xmm4           # (0.75 - z) / 0.50 = fz
    minsd %xmm15, %xmm4           # min(fz, 1.0)

    # f = max(a, fz)
    maxsd %xmm1, %xmm4            # max(a, fz)
    movapd %xmm4, %xmm0           # f = max(a, fz)

.Lno_velocity_change:
    # flat[i] = min(f, 1.0)
    minsd %xmm15, %xmm0           # min(f, 1.0)
    movsd %xmm0, (%r9,%r10,8)     # flat[i] = result

    incq %r10
    cmpq %r11, %r10
    jl .Lloop

.Lend:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0: .double 1.0
.LC1: .double 0.85
.LC2: .double 0.10
.LC3: .double 0.75
.LC4: .double 0.50
.LC5: .double 1e-99
.Lmask: .quad 0x7fffffffffffffff   # mask to clear sign bit
