.globl ni_flattening
.type ni_flattening, @function

.text

ni_flattening:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat

    # Constants we'll need frequently
    vmovapd .Lconst_one(%rip), %ymm14          # all 1.0
    vmovapd .Lconst_zero(%rip), %ymm15         # all 0.0
    vmovapd .Lconst_085(%rip), %ymm13          # 0.85
    vmovapd .Lconst_075(%rip), %ymm12          # 0.75
    vmovapd .Lconst_010(%rip), %ymm11          # 0.10
    vmovapd .Lconst_050(%rip), %ymm10          # 0.50
    vmovapd .Lconst_1e99(%rip), %ymm9          # 1e-99

    # Loop over i = 0 .. n-1
    xorl %eax, %eax                            # i = 0
    testq %rdi, %rdi
    jle .Lloop_end

.Lloop_start:
    # Compute indices for q accesses
    # q layout: 7 doubles per cell, cells index -2..n+1
    # q_ptr = q + 7*(cell_index+2)
    # For cell i:
    #   base_i = q + 7*(i+2)
    #   i-1 => q + 7*(i+1)
    #   i+1 => q + 7*(i+3)
    #   i-2 => q + 7*i
    #   i+2 => q + 7*(i+4)

    movq %rsi, %r8                             # base q
    # Compute 7*i in rcx
    movq %rax, %rcx
    imulq $7, %rcx, %rcx
    leaq (%r8,%rcx,8), %r9                     # q + 7*i*8 = q + 56*i (i-2 cell start)

    # i-1 cell start = q + 7*(i+1)*8
    leaq 56(%r9), %r10                          # + 56 => i+1? wait let's recalc properly

    # Let's do direct: 
    # q + 7*(i+2)*8 for cell i
    leaq (%r8,%rcx,8), %rbx                     # q + 56*i
    leaq 112(%rbx), %r11                        # +112 => i+2? Actually 112 = 2*56, so cell i+2 is at +112 from i-2 start
    # cell i-1: +56
    leaq 56(%rbx), %r10                         # i-1
    # cell i+1: +168 (3*56)
    leaq 168(%rbx), %r12                        # i+1
    # cell i+2: +224 (4*56)
    leaq 224(%rbx), %r13                        # i+2

    # Load pressures (index 4 in each cell)
    vmovsd 32(%r10), %xmm0                     # p(i-1)
    vmovsd 32(%r12), %xmm1                     # p(i+1)
    vsubsd %xmm0, %xmm1, %xmm0                 # d = p(i+1) - p(i-1)
    vandpd .Labs_mask(%rip), %xmm0, %xmm1      # abs(d)
    vcvtsd2ss %xmm1, %xmm1, %xmm0              # convert to float for a moment? Actually we'll keep double

    # Load p(i+2) and p(i-2)
    vmovsd 32(%r13), %xmm2                     # p(i+2)
    vmovsd 32(%rbx), %xmm3                     # p(i-2)
    vsubsd %xmm3, %xmm2, %xmm2                 # denom = p(i+2) - p(i-2)
    vandpd .Labs_mask(%rip), %xmm2, %xmm2      # abs(denom)
    # max(denom, 1e-99)
    vmovsd .Lconst_1e99_val(%rip), %xmm3
    vmaxsd %xmm3, %xmm2, %xmm2

    vdivsd %xmm2, %xmm1, %xmm1                 # b = abs(d)/max(abs(denom),1e-99)

    # z = abs(d) / (gamma * p_i)
    vmovsd 24(%rbx), %xmm2                     # gamma_i (index 5? Actually order: density(0), vx(1), vy(2), vz(3), pressure(4), gamma(5), energy(6)) -> gamma at offset 40
    # Wait! Let's double-check: The layout says: density, x-velocity, y-velocity, z-velocity, pressure, gamma, energy.
    # So offsets: 0,8,16,24,32,40,48. So gamma is at +40.
    vmovsd 40(%rbx), %xmm2                     # gamma_i
    vmovsd 32(%rbx), %xmm3                     # p_i
    vmulsd %xmm2, %xmm3, %xmm2                 # gamma * p_i
    vdivsd %xmm2, %xmm1, %xmm3                 # z = abs(d)/(gamma*p_i)

    # Compute term1 = (0.85 - b)/0.10, clamp to [0,1]
    vmovsd .Lconst_085_val(%rip), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4                 # 0.85 - b
    vdivsd .Lconst_010_val(%rip), %xmm4, %xmm4 # /0.10
    # clamp lower 0
    vmaxsd .Lconst_zero_val(%rip), %xmm4, %xmm4
    # clamp upper 1
    vminss .Lconst_one_val(%rip), %xmm4, %xmm4

    # Compute term2 = (0.75 - z)/0.50, capped at 1 (i.e., clamp to [0,1])
    vmovsd .Lconst_075_val(%rip), %xmm5
    vsubsd %xmm3, %xmm5, %xmm5                 # 0.75 - z
    vdivsd .Lconst_050_val(%rip), %xmm5, %xmm5
    vmaxsd .Lconst_zero_val(%rip), %xmm5, %xmm5
    vminss .Lconst_one_val(%rip), %xmm5, %xmm5

    # term = max(term1, term2)
    vmaxsd %xmm5, %xmm4, %xmm6                 # max

    # Check condition: vx(i+1) < vx(i) ?
    # vx is at offset 8 in each cell
    vmovsd 8(%r12), %xmm7                      # vx(i+1)
    vmovsd 8(%rbx), %xmm8                      # vx(i)  -> actually rbx is i-2 base! Wait careful!
    # Let's recalc: rbx = q + 56*i (cell i-2 start)
    # So vx(i) is at offset 8 from cell i start, which is rbx + 2*56 = +112.
    # Let's fix bases properly:
    # We'll recompute base_i = q + 7*(i+2)*8 = rbx + 112
    leaq 112(%rbx), %r14                        # cell i start
    vmovsd 8(%r14), %xmm8                      # vx(i)
    vmovsd 8(%r12), %xmm7                      # vx(i+1)

    vcomisd %xmm8, %xmm7
    jae .Lelse_flat_one

    # If vx(i+1) < vx(i), flat[i] = max(term1, term2) trimmed to 1
    vcvtsd2ss %xmm6, %xmm6, %xmm6
    vcvtss2sd %xmm6, %xmm6, %xmm6
    jmp .Lstore

.Lelse_flat_one:
    vmovapd .Lconst_one_val(%rip), %xmm6

.Lstore:
    # Store flat[i] = xmm6 (as double)
    vmovsd %xmm6, (%rdx,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jl .Lloop_start

.Lloop_end:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
.Lconst_one:
    .double 1.0
    .fill 3,8,0
.Lconst_zero:
    .fill 4,8,0
.Lconst_085:
    .double 0.85
    .fill 3,8,0
.Lconst_075:
    .double 0.75
    .fill 3,8,0
.Lconst_010:
    .double 0.10
    .fill 3,8,0
.Lconst_050:
    .double 0.50
    .fill 3,8,0
.Lconst_1e99:
    .double 1e-99
    .fill 3,8,0
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lconst_1e99_val:
    .double 1e-99
.Lconst_zero_val:
    .double 0.0
.Lconst_one_val:
    .double 1.0
.Lconst_085_val:
    .double 0.85
.Lconst_075_val:
    .double 0.75
.Lconst_010_val:
    .double 0.10
.Lconst_050_val:
    .double 0.50
.size ni_flattening, .-ni_flattening
