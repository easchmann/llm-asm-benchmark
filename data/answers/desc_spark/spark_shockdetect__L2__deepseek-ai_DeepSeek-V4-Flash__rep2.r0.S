/* spark_shockdetect.S */
.globl spark_shockdetect
.text

spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp              # align stack

    # We process cells i=0..n-1
    # q layout: q[7*(j+1)+v], j = -1..n
    # For cell i, we need j=i-1, i, i+1

    # Precompute tau = tiny
    movsd %xmm0, %xmm13         # tau in xmm13

    # We'll loop i from 0 to n-1
    xorl  %r14d, %r14d          # i = 0
    movq  %rdi, %r15            # n

    # Precompute constants: 0.5, 0.1
    movsd .Lhalf(%rip), %xmm14  # 0.5
    movsd .Lone_ten(%rip), %xmm15  # 0.1

.Lloop:
    cmpq  %r15, %r14
    jge   .Ldone

    # Compute indices: i-1, i, i+1 as longs
    movq  %r14, %rax
    decq  %rax                  # i-1
    movq  %r14, %rbx
    incq  %rbx                  # i+1

    # Load q for i-1
    leaq  7(%rax), %rcx         # (i-1)+1 = i
    imulq $7, %rcx, %rcx
    leaq  (%rsi,%rcx,8), %r8    # q + 7*i

    # q for i
    movq  %r14, %rcx
    incq  %rcx
    imulq $7, %rcx, %rcx
    leaq  (%rsi,%rcx,8), %r9

    # q for i+1
    movq  %rbx, %rcx
    incq  %rcx
    imulq $7, %rcx, %rcx
    leaq  (%rsi,%rcx,8), %r10

    # Load density, velocity, pressure, gamma for each cell
    # Cell i-1
    movsd (%r8), %xmm0          # rho_{-1}
    movsd 8(%r8), %xmm1         # u_{-1}
    movsd 32(%r8), %xmm2        # p_{-1}
    movsd 40(%r8), %xmm3        # gamma_{-1}

    # Cell i
    movsd (%r9), %xmm4          # rho_i
    movsd 8(%r9), %xmm5         # u_i
    movsd 32(%r9), %xmm6        # p_i
    movsd 40(%r9), %xmm7        # gamma_i

    # Cell i+1
    movsd (%r10), %xmm8         # rho_{i+1}
    movsd 8(%r10), %xmm9        # u_{i+1}
    movsd 32(%r10), %xmm10      # p_{i+1}
    movsd 40(%r10), %xmm11      # gamma_{i+1}

    # Compute c_j = sqrt(gamma_j * p_j / max(rho_j, tau))
    # c_{i-1}
    movsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12         # gamma*p
    movsd %xmm0, %xmm1          # temp max
    comisd %xmm13, %xmm1
    jbe   .Luse_tau_prev
    jmp   .Lprevc
.Luse_tau_prev:
    movsd %xmm13, %xmm1
.Lprevc:
    divsd %xmm1, %xmm12
    sqrtsd %xmm12, %xmm12       # c_{i-1}

    # c_i
    movsd %xmm7, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm4, %xmm2
    comisd %xmm13, %xmm2
    jbe   .Luse_tau_cur
    jmp   .Lcurc
.Luse_tau_cur:
    movsd %xmm13, %xmm2
.Lcurc:
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1         # c_i

    # c_{i+1}
    movsd %xmm11, %xmm2
    mulsd %xmm10, %xmm2
    movsd %xmm8, %xmm3
    comisd %xmm13, %xmm3
    jbe   .Luse_tau_next
    jmp   .Lnextc
.Luse_tau_next:
    movsd %xmm13, %xmm3
.Lnextc:
    divsd %xmm3, %xmm2
    sqrtsd %xmm2, %xmm2         # c_{i+1}

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minss %xmm1, %xmm12
    minss %xmm2, %xmm12         # c_min in xmm12 (low)

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd %xmm2, %xmm13         # temp use p_i+1
    minss %xmm6, %xmm2
    minss %xmm10, %xmm2         # p_min in xmm2 (scalar double but only low)

    # D_i = 0.5*(u_{i+1} - u_{i-1})
    movsd %xmm9, %xmm0
    subsd %xmm1, %xmm0          # u_next - u_prev (xmm1 still holds u_prev from earlier? no, overwritten. We'll reload)
    # Actually we lost u_prev earlier. Need to reload.
    movsd 8(%r8), %xmm1
    movsd 8(%r10), %xmm0
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0         # D_i

    # G_i = |0.5*(p_{i+1} - p_{i-1})|
    movsd 32(%r10), %xmm1
    subsd 32(%r8), %xmm1
    mulsd %xmm14, %xmm1
    unpcklpd %xmm1, %xmm1
    movsd %xmm1, %xmm3
    subsd %xmm3, %xmm1
    subsd %xmm1, %xmm3
    # simpler: use andpd to clear sign
    movsd %xmm3, %xmm1          # G_i (positive)

    # Check G_i >= 0.5 * p_min
    mulsd %xmm14, %xmm2         # 0.5*p_min
    comisd %xmm2, %xmm1
    jb    .Lno_shock

    # Check D_i <= -0.1 * c_min
    movsd %xmm12, %xmm3
    mulsd %xmm15, %xmm3
    xorps %xmm4, %xmm4
    subsd %xmm3, %xmm4          # -0.1*c_min
    comisd %xmm4, %xmm0
    ja    .Lno_shock

    # shock[i] = 1
    movq  $1, (%rdx,%r14,8)
    jmp   .Lnext

.Lno_shock:
    movq  $0, (%rdx,%r14,8)

.Lnext:
    incq  %r14
    jmp   .Lloop

.Ldone:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.section .rodata
.align 8
.Lhalf:    .double 0.5
.Lone_ten: .double 0.1
