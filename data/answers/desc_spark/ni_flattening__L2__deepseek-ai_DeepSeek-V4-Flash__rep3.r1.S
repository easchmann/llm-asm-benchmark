    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)
    #
    # q layout: 7 doubles per cell, cells -2 to n+1:
    #   q[7*(i+2) + 0] = density
    #   q[7*(i+2) + 1] = x-velocity
    #   q[7*(i+2) + 2] = y-velocity
    #   q[7*(i+2) + 3] = z-velocity
    #   q[7*(i+2) + 4] = pressure
    #   q[7*(i+2) + 5] = gamma
    #   q[7*(i+2) + 6] = internal energy per unit volume

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move flat pointer to a safe register
    mov %rdx, %r15                  # r15 = flat

    # Constants
    movsd .Leta(%rip), %xmm11       # eta = 1e-99
    movsd .Lbmax(%rip), %xmm12      # 0.85
    movsd .Lbmin(%rip), %xmm13      # 0.75
    movsd .Lzmin(%rip), %xmm14      # 0.25
    movsd .Lone(%rip), %xmm15       # 1.0

    # Loop over i = 0 to n-1
    xor %r8, %r8                    # i = 0
.Lloop:
    cmp %rdi, %r8
    jge .Ldone

    # Compute indices for q accesses:
    #   For cell j, q pointer = q + 7*(j+2)
    #   We need: i-2, i-1, i, i+1, i+2
    lea -2(%r8), %rax               # i-2
    lea -1(%r8), %rcx               # i-1
    mov %r8, %rdx                   # i
    lea 1(%r8), %r9                 # i+1
    lea 2(%r8), %r10                # i+2

    # Convert to byte offsets (multiply by 7*8=56)
    imul $56, %rax, %rax
    imul $56, %rcx, %rcx
    imul $56, %rdx, %rdx
    imul $56, %r9, %r9
    imul $56, %r10, %r10

    # Load pressures: p_{i-1}, p_{i+1}, p_{i-2}, p_{i+2}
    # pressure offset is +4*8 = +32
    movsd 32(%rsi,%rax), %xmm0     # p_{i-2}
    movsd 32(%rsi,%rcx), %xmm1     # p_{i-1}
    movsd 32(%rsi,%rdx), %xmm2     # p_i
    movsd 32(%rsi,%r9), %xmm3      # p_{i+1}
    movsd 32(%rsi,%r10), %xmm4     # p_{i+2}

    # Delta_p = |p_{i+1} - p_{i-1}|
    subsd %xmm1, %xmm3
    andpd .Labsmask(%rip), %xmm3   # absolute value
    movsd %xmm3, %xmm5             # store Delta_p in xmm5

    # Denominator for b: |p_{i+2} - p_{i-2}|
    subsd %xmm0, %xmm4
    andpd .Labsmask(%rip), %xmm4   # absolute value

    # max(eta, |p_{i+2} - p_{i-2}|)
    maxsd %xmm11, %xmm4

    # b = Delta_p / max(eta, ...)
    divsd %xmm4, %xmm5

    # Z = Delta_p / (gamma_i * p_i)
    # Load gamma_i (offset +5*8=40)
    movsd 40(%rsi,%rdx), %xmm6     # gamma_i
    mulsd %xmm2, %xmm6             # gamma_i * p_i
    divsd %xmm6, %xmm3             # Z = Delta_p / (gamma_i*p_i)

    # a = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
    movsd %xmm12, %xmm0             # 0.85
    subsd %xmm5, %xmm0             # 0.85 - b
    movsd .Lrange1(%rip), %xmm1    # 0.10 (0.85-0.75)
    divsd %xmm1, %xmm0             # (0.85 - b) / 0.10

    # Clamp to [0,1]
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0             # max(0, ...)
    minpd %xmm15, %xmm0            # min(1, ...)
    movsd %xmm0, %xmm7             # store a

    # Check u_{i+1} < u_i
    # x-velocity offset = +1*8 = +8
    movsd 8(%rsi,%rcx), %xmm8      # u_{i-1}  (u_i)
    movsd 8(%rsi,%r9), %xmm9       # u_{i+1}
    comisd %xmm8, %xmm9            # compare u_{i+1} vs u_i
    jae .Lnot_shock

    # If u_{i+1} < u_i: f = max(a, min(1, (0.75 - Z)/(0.75-0.25)))
    movsd %xmm13, %xmm0            # 0.75
    subsd %xmm3, %xmm0             # 0.75 - Z
    movsd .Lrange2(%rip), %xmm1    # 0.50 (0.75-0.25)
    divsd %xmm1, %xmm0             # (0.75 - Z) / 0.50

    # Clamp to [0,1]
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    minpd %xmm15, %xmm0

    # f = max(a, min(1,...))
    maxsd %xmm7, %xmm0
    jmp .Lstore

.Lnot_shock:
    movsd %xmm15, %xmm0            # f = 1.0

.Lstore:
    # flat[i] = f
    movsd %xmm0, (%r15,%r8,8)

    inc %r8
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
.Leta:      .double 1e-99
.Lbmax:     .double 0.85
.Lbmin:     .double 0.75
.Lzmin:     .double 0.25
.Lone:      .double 1.0
.Lrange1:   .double 0.10
.Lrange2:   .double 0.50
.Labsmask:  .quad 0x7fffffffffffffff
