.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # rdi: n (long)
    # rsi: q (const double*)
    # rdx: flat (double*)

    # Preserve callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # For alignment

    # Initialize loop counter i = 0
    xorl %eax, %eax

    # Loop label
.Lloop:
    # On each iteration: compute flat[i]

    # q index for cell i (offset 7*(i+2))
    # i in rax; compute registers for q accesses
    mov %rax, %r8
    add $2, %r8             # r8 = i+2
    imul $7, %r8, %r8       # r8 = 7*(i+2) in q array (element index)
    # r8 in double units; convert to bytes: *8
    lea (%r8,%r8,8), %r9    # r9 = 9*7*(i+2)?? No, this is *7*8: r9 = r8*8 (bytes)
    # Better: compute directly

    # Actually we need byte offsets: q_offset(i) = 7*(i+2)*8
    # For cell i, q_base = q + 7*8*(i+2)

    leaq (%rsi), %r10       # q base
    # Compute offset: 7*(i+2)*8 = 56*(i+2)
    mov %rax, %rcx
    add $2, %rcx
    leaq 0(,%rcx,56), %r11  # r11 = 56*(i+2) bytes
    addq %r11, %r10         # r10 = &q[7*(i+2)+0] = &cell[i].DENS

    # Now load pressures at i-2, i-1, i+1, i+2
    # In bytes: density = offset 0, velx=8, vely=16, velz=24, pres=32, gamc=40, rhoe=48
    # Pressure at cell j: q[7*(j+2)+4]  -> offset 32
    # So prep for loads:
    mov -%5*56(%r10), %xmm0  # this is not valid; use register arithmetic

    # Easier: compute pointers for each pressure
    # P(i-2) = q + 56*(i)   (since i-2+2 = i)
    # P(i-1) = q + 56*(i+1)
    # P(i+1) = q + 56*(i+3)
    # P(i+2) = q + 56*(i+4)

    # Also need VELX(i) and VELX(i+1) = at +8 offset
    # GAMC(i) = at +40

    # Better approach: compute two q pointers
    # q_ptr_i2 = &q[7*(i-2+2)+PRES] = &q[7*i + 4]
    # Actually we need to be careful with brackets.

    # Let's do:

    # For clarity, use registers for pointers to required fields

    # Pointer to PRES(i-2): q + 56*i        + 32
    leaq (%rsi), %r12
    mov %rax, %rcx          # i
    imul $56, %rcx, %rcx    # 56*i
    leaq (%r12,%rcx), %r13  # r13 = &q[0] + 56*i = &q[7*i] (cell i-2)
    addq $32, %r13          # r13 = &q[7*i+4] = PRES of cell i-2

    # Pointer to PRES(i-1): q + 56*(i+1) + 32
    mov %rax, %rcx
    incq %rcx               # i+1
    imul $56, %rcx, %rcx
    leaq (%r12,%rcx), %r14
    addq $32, %r14          # r14 = &PRES(i-1)

    # Pointer to PRES(i+1): q + 56*(i+3) + 32
    mov %rax, %rcx
    addq $3, %rcx
    imul $56, %rcx, %rcx
    leaq (%r12,%rcx), %rbx
    addq $32, %rbx          # rbx = &PRES(i+1)

    # Pointer to PRES(i+2): q + 56*(i+4) + 32
    mov %rax, %rcx
    addq $4, %rcx
    imul $56, %rcx, %rcx
    leaq (%r12,%rcx), %r15
    addq $32, %r15          # r15 = &PRES(i+2)

    # Load pressures
    vmovsd (%r13), %xmm0    # dp2_left = PRES(i-2)
    vmovsd (%r14), %xmm1    # dp_left  = PRES(i-1)
    vmovsd (%rbx), %xmm2    # dp_right = PRES(i+1)
    vmovsd (%r15), %xmm3    # dp2_right = PRES(i+2)

    # Compute dp = Q(i+1,PRES) - Q(i-1,PRES)
    vsubsd %xmm1, %xmm2, %xmm4   # dp = right - left
    # Absolute value
    vandpd .Labs_mask(%rip), %xmm4, %xmm4

    # Compute dp2 = Q(i+2,PRES) - Q(i-2,PRES)
    vsubsd %xmm0, %xmm3, %xmm5   # dp2 = right2 - left2
    vandpd .Labs_mask(%rip), %xmm5, %xmm5

    # max(dp2, 1e-99)
    vmovsd .Ltiny(%rip), %xmm6
    vmaxsd %xmm5, %xmm6, %xmm6   # xmm6 = max(dp2, tiny)

    # b = dp / max
    vdivsd %xmm6, %xmm4, %xmm7   # xmm7 = b

    # Load GAMC(i) and PRES(i) for z
    # Pointer to cell i (0 index in q: 7*(i+2))
    mov %rax, %rcx
    add $2, %rcx
    imul $56, %rcx, %rcx
    leaq (%r12,%rcx), %r8        # &q[7*(i+2)] (cell i)
    vmovsd 40(%r8), %xmm8        # gamma
    vmovsd 32(%r8), %xmm9        # pressure

    # z = dp / (gamma * pressure)
    vmulsd %xmm8, %xmm9, %xmm10  # gamma*pressure
    vmovsd %xmm4, %xmm11         # dp (still in xmm4, note preserved)
    vdivsd %xmm10, %xmm11, %xmm11 # z

    # a = (0.85 - b) / 0.10
    vmovsd .Lc85(%rip), %xmm12
    vsubsd %xmm7, %xmm12, %xmm13  # 0.85 - b
    vmovsd .Lc10(%rip), %xmm14
    vdivsd %xmm14, %xmm13, %xmm13  # a

    # clamp a to [0,1]
    vmovsd .Lone(%rip), %xmm15
    vmaxsd .Lzero(%rip), %xmm13, %xmm13
    vminpd %xmm15, %xmm13, %xmm13    # a in [0,1]

    # f = 1.0
    vmovsd .Lone(%rip), %xmm0        # f = 1.0

    # Check Q(i+1,VELX) < Q(i,VELX)
    # VELX(i) is at offset 8 of cell i
    # VELX(i+1) is at offset 8 of cell i+1 = q + 56*(i+3)
    vmovsd 8(%r8), %xmm1            # VELX(i)
    # pointer to cell i+1: q + 56*(i+3)
    mov %rax, %rcx
    add $3, %rcx
    imul $56, %rcx, %rcx
    leaq (%r12,%rcx), %r9
    vmovsd 8(%r9), %xmm2            # VELX(i+1)
    vcomisd %xmm1, %xmm2
    jae .Lskip_if              # if not (velx(i+1) < velx(i)) skip

    # fz = (0.75 - z) / 0.50
    vmovsd .Lc75(%rip), %xmm3
    vsubsd %xmm11, %xmm3, %xmm3     # 0.75 - z
    vmovsd .Lc50(%rip), %xmm4
    vdivsd %xmm4, %xmm3, %xmm3      # fz

    # clamp fz to max 1.0
    vmaxsd %xmm3, %xmm15, %xmm3     # min? Actually we want fz <=1: so we take min(fz,1)
    vminpd %xmm15, %xmm3, %xmm3     # fz = min(fz,1)

    # f = max(a, fz)
    vmaxsd %xmm13, %xmm3, %xmm0     # f = max(a, fz)
.Lskip_if:

    # flat[i] = min(f,1.0)
    vminpd %xmm15, %xmm0, %xmm0     # final value

    # Store to flat[i]
    mov %rax, %rcx
    leaq (%rdx,%rcx,8), %r10
    vmovsd %xmm0, (%r10)

    # Increment i
    incq %rax
    cmpq %rdi, %rax
    jl .Lloop

    # Restore callee-saved regs and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lzero:
    .double 0.0
.Lone:
    .double 1.0
.Lc10:
    .double 0.10
.Lc50:
    .double 0.50
.Lc75:
    .double 0.75
.Lc85:
    .double 0.85

.size ni_flattening, .-ni_flattening
