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

    xorl %eax, %eax         # i = 0

.Lloop:
    # Compute q base pointer for cell i: q + 56*(i+2)
    mov %rax, %rcx
    add $2, %rcx
    imul $56, %rcx, %rcx
    leaq (%rsi,%rcx), %r10   # r10 = q + 56*(i+2)

    # Load pressures for dp and dp2
    leaq -112(%r10), %r8     # &q[7*(i)] 
    vmovsd 32(%r8), %xmm0    # PRES(i-2)
    leaq -56(%r10), %r8
    vmovsd 32(%r8), %xmm1    # PRES(i-1)
    leaq 56(%r10), %r8
    vmovsd 32(%r8), %xmm2    # PRES(i+1)
    leaq 112(%r10), %r8
    vmovsd 32(%r8), %xmm3    # PRES(i+2)

    # dp = |PRES(i+1) - PRES(i-1)|
    vsubsd %xmm1, %xmm2, %xmm4
    vandpd .Labs_mask(%rip), %xmm4, %xmm4

    # dp2 = |PRES(i+2) - PRES(i-2)|
    vsubsd %xmm0, %xmm3, %xmm5
    vandpd .Labs_mask(%rip), %xmm5, %xmm5

    # max(dp2, 1e-99)
    vmovsd .Ltiny(%rip), %xmm6
    vmaxsd %xmm5, %xmm6, %xmm6

    # b = dp / max(dp2, tiny)
    vdivsd %xmm6, %xmm4, %xmm7

    # Load GAMC(i) and PRES(i)
    vmovsd 40(%r10), %xmm8    # gamma
    vmovsd 32(%r10), %xmm9    # pressure

    # z = dp / (gamma * pressure)
    vmulsd %xmm8, %xmm9, %xmm10
    vdivsd %xmm10, %xmm4, %xmm11

    # a = (0.85 - b) / 0.10
    vmovsd .Lc85(%rip), %xmm12
    vsubsd %xmm7, %xmm12, %xmm13
    vmovsd .Lc10(%rip), %xmm14
    vdivsd %xmm14, %xmm13, %xmm13

    # clamp a to [0,1]
    vmovsd .Lzero(%rip), %xmm0
    vmaxsd %xmm0, %xmm13, %xmm13
    vmovsd .Lone(%rip), %xmm15
    vminsd %xmm15, %xmm13, %xmm13

    # f = 1.0
    vmovsd .Lone(%rip), %xmm0

    # Check Q(i+1,VELX) < Q(i,VELX)
    vmovsd 8(%r10), %xmm1    # VELX(i)
    leaq 56(%r10), %r9
    vmovsd 8(%r9), %xmm2     # VELX(i+1)
    vcomisd %xmm1, %xmm2
    jae .Lskip_if

    # fz = (0.75 - z) / 0.50
    vmovsd .Lc75(%rip), %xmm3
    vsubsd %xmm11, %xmm3, %xmm3
    vmovsd .Lc50(%rip), %xmm4
    vdivsd %xmm4, %xmm3, %xmm3

    # fz = min(fz, 1.0)
    vminsd %xmm15, %xmm3, %xmm3

    # f = max(a, fz)
    vmaxsd %xmm13, %xmm3, %xmm0

.Lskip_if:
    # flat[i] = min(f, 1.0)
    vminsd %xmm15, %xmm0, %xmm0

    # Store to flat[i]
    mov %rax, %rcx
    leaq (%rdx,%rcx,8), %r10
    vmovsd %xmm0, (%r10)

    incq %rax
    cmpq %rdi, %rax
    jl .Lloop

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
