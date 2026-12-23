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
    # Compute q base pointer for cell i: q + 56*(i+2)
    # r10 = &q[7*(i+2)]
    mov %rax, %rcx
    add $2, %rcx
    imul $56, %rcx, %rcx
    leaq (%rsi,%rcx), %r10   # r10 = q + 56*(i+2)

    # Load pressures for dp calculation
    # PRES(i-2) = q + 56*(i) + 32
    leaq -112(%r10), %r8     # r8 = q + 56*i
    vmovsd 32(%r8), %xmm0    # PRES(i-2)
    
    # PRES(i-1) = q + 56*(i+1) + 32
    leaq -56(%r10), %r8
    vmovsd 32(%r8), %xmm1    # PRES(i-1)
    
    # PRES(i+1) = q + 56*(i+3) + 32
    leaq 56(%r10), %r8
    vmovsd 32(%r8), %xmm2    # PRES(i+1)
    
    # PRES(i+2) = q + 56*(i+4) + 32
    leaq 112(%r10), %r8
    vmovsd 32(%r8), %xmm3    # PRES(i+2)

    # Compute dp = Q(i+1,PRES) - Q(i-1,PRES)
    vsubsd %xmm1, %xmm2, %xmm4   # dp = PRES(i+1) - PRES(i-1)
    vandpd .Labs_mask(%rip), %xmm4, %xmm4  # |dp|

    # Compute dp2 = Q(i+2,PRES) - Q(i-2,PRES)
    vsubsd %xmm0, %xmm3, %xmm5   # dp2 = PRES(i+2) - PRES(i-2)
    vandpd .Labs_mask(%rip), %xmm5, %xmm5  # |dp2|

    # max(dp2, 1e-99)
    vmovsd .Ltiny(%rip), %xmm6
    vmaxsd %xmm5, %xmm6, %xmm6   # xmm6 = max(dp2, tiny)

    # b = dp / max
    vdivsd %xmm6, %xmm4, %xmm7   # xmm7 = b

    # Load GAMC(i) and PRES(i) for z
    vmovsd 40(%r10), %xmm8       # gamma
    vmovsd 32(%r10), %xmm9       # pressure

    # z = dp / (gamma * pressure)
    vmulsd %xmm8, %xmm9, %xmm10  # gamma*pressure
    vmovsd %xmm4, %xmm11         # dp (still in xmm4)
    vdivsd %xmm10, %xmm11, %xmm11 # z

    # a = (0.85 - b) / 0.10
    vmovsd .Lc85(%rip), %xmm12
    vsubsd %xmm7, %xmm12, %xmm13  # 0.85 - b
    vmovsd .Lc10(%rip), %xmm14
    vdivsd %xmm14, %xmm13, %xmm13  # a

    # clamp a to [0,1]
    vmovsd .Lone(%rip), %xmm15
    vmovsd .Lzero(%rip), %xmm0
    vmaxsd %xmm0, %xmm13, %xmm13
    vminpd %xmm15, %xmm13, %xmm13    # a in [0,1]

    # f = 1.0
    vmovsd .Lone(%rip), %xmm0        # f = 1.0

    # Check Q(i+1,VELX) < Q(i,VELX)
    vmovsd 8(%r10), %xmm1            # VELX(i)
    leaq 56(%r10), %r9               # &q[7*(i+3)]
    vmovsd 8(%r9), %xmm2             # VELX(i+1)
    vcomisd %xmm1, %xmm2
    jae .Lskip_if              # if not (velx(i+1) < velx(i)) skip

    # fz = (0.75 - z) / 0.50
    vmovsd .Lc75(%rip), %xmm3
    vsubsd %xmm11, %xmm3, %xmm3     # 0.75 - z
    vmovsd .Lc50(%rip), %xmm4
    vdivsd %xmm4, %xmm3, %xmm3      # fz

    # clamp fz to max 1.0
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
