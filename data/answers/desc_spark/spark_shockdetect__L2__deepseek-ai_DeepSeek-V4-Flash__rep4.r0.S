.text
.globl spark_shockdetect

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   n      → rdi
#   q      → rsi
#   tiny   → xmm0
#   shock  → rdx

spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store tiny in an xmm register that we keep constant
    movsd   %xmm0, %xmm15

    # Loop index i from 0 to n-1
    xorl    %r12d, %r12d              # i = 0

.Lloop:
    cmpq    %rdi, %r12                # if i >= n, exit
    jge     .Ldone

    # Compute pointers for cells i-1, i, i+1
    leaq    (%r12,%r12,2), %r13       # i*3
    leaq    (%r13,%r13,2), %r13       # i*9  (used for offsets from q base later)

    # For cell indices:
    # cell_k base = q + 7*(k+1)
    # We'll compute q_i-1, q_i, q_i+1 addresses.
    leaq    -7(%rsi,%r13,8), %r14     # q_i-1   (since i*9*8 = 72*i -> adjust)
    # Actually the above may not align; better use simpler add-loop:
    # We'll do local pointers: 
    movq    %rsi, %r8                 # base q
    movq    %r12, %r9                 # i
    leaq    (%r9,%r9,2), %r9          # 3*i
    leaq    (%r9,%r9,2), %r9          # 9*i
    leaq    (%r8,%r9,8), %r10         # q + 72*i  → this is start of cell i? Actually cell i index -> q[7*(i+1)] => offset 56*(i+1) = 56*i+56.
    # Better: solve carefully. Let's use direct scaling.

    # Let's recalc:
    # cell index i   : offset = 7*(i+1) doubles = 56*i+56 bytes
    # cell index i-1 : offset = 7*i       = 56*i bytes
    # cell index i+1 : offset = 7*(i+2)   = 56*i+112 bytes

    # So:
    movq    %rsi, %rax                # q base
    movq    %r12, %rcx                # i
    imulq   $56, %rcx, %rcx           # 56*i
    movq    %rax, %r8                 # q
    addq    %rcx, %r8                 # q + 56*i  → cell i-1 offset start
    leaq    56(%r8), %r9              # q + 56*i+56 → cell i
    leaq    112(%r8), %r10            # q + 56*i+112 → cell i+1

    # Load rho, u, p, gamma for each cell:
    # density: offset 0
    # x-velocity: offset 1
    # pressure: offset 4
    # gamma: offset 5

    # ---- Cell i-1 ----
    movsd   (%r8), %xmm1              # rho_{i-1}
    movsd   8(%r8), %xmm2             # u_{i-1}
    movsd   32(%r8), %xmm3            # p_{i-1}
    movsd   40(%r8), %xmm4            # gamma_{i-1}

    # ---- Cell i ----
    movsd   (%r9), %xmm5              # rho_i
    movsd   8(%r9), %xmm6             # u_i
    movsd   32(%r9), %xmm7            # p_i
    movsd   40(%r9), %xmm8            # gamma_i

    # ---- Cell i+1 ----
    movsd   (%r10), %xmm9             # rho_{i+1}
    movsd   8(%r10), %xmm10           # u_{i+1}
    movsd   32(%r10), %xmm11          # p_{i+1}
    movsd   40(%r10), %xmm12          # gamma_{i+1}

    # Compute c for each cell: c = sqrt(gamma * p / max(rho, tau))
    # We'll do: 
    #   tmp = max(rho, tau) ; tmp = gamma * p / tmp ; c = sqrt(tmp)
    # We'll compute for three cells, store c in xmm13 (i-1), xmm14 (i), xmm15 (i+1) -- but xmm15 used for tau, so we'll use other regs.

    movsd   %xmm15, %xmm13            # tau
    maxsd   %xmm1, %xmm13             # max(rho_{i-1}, tau)
    mulsd   %xmm4, %xmm3              # gamma * p
    divsd   %xmm13, %xmm3             # (gamma*p)/max
    sqrtsd  %xmm3, %xmm14             # c_{i-1} → xmm14

    movsd   %xmm15, %xmm13
    maxsd   %xmm5, %xmm13
    mulsd   %xmm8, %xmm7
    divsd   %xmm13, %xmm7
    sqrtsd  %xmm7, %xmm1              # c_i → xmm1

    movsd   %xmm15, %xmm13
    maxsd   %xmm9, %xmm13
    mulsd   %xmm12, %xmm11
    divsd   %xmm13, %xmm11
    sqrtsd  %xmm11, %xmm2             # c_{i+1} → xmm2

    # Compute c_min = min of the three
    minpd   %xmm2, %xmm14             # min(c_{i-1}, c_{i+1}) in low part
    minpd   %xmm1, %xmm14             # min with c_i

    # Also compute p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd   32(%r8), %xmm3            # reload p_{i-1}
    movsd   32(%r9), %xmm7            # p_i
    movsd   32(%r10), %xmm11          # p_{i+1}
    minpd   %xmm7, %xmm3
    minpd   %xmm11, %xmm3             # p_min

    # D_i = 0.5*(u_{i+1} - u_{i-1})
    movsd   8(%r10), %xmm4            # u_{i+1}
    movsd   8(%r8), %xmm5             # u_{i-1}
    subsd   %xmm5, %xmm4
    mulsd   .Lhalf(%rip), %xmm4       # 0.5*

    # G_i = fabs(0.5*(p_{i+1} - p_{i-1}))
    movsd   32(%r10), %xmm5
    movsd   32(%r8), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   .Lhalf(%rip), %xmm5
    andpd   .Labsmask(%rip), %xmm5    # absolute value

    # Check G_i >= 0.5 * p_min
    mulsd   .Lhalf(%rip), %xmm3       # 0.5 * p_min
    ucomisd %xmm5, %xmm3              # compare p_min*0.5 vs G_i
    ja      .Lnotshock                # if p_min*0.5 > G_i, no shock

    # Check D_i <= -0.1 * c_min
    mulsd   .Lneg01(%rip), %xmm14     # -0.1 * c_min
    ucomisd %xmm14, %xmm4             # compare D vs -0.1*c_min
    ja      .Lnotshock                # if D > -0.1*c_min, no shock

    # It's a shock
    movq    $1, (%rdx,%r12,8)
    jmp     .Lnext

.Lnotshock:
    movq    $0, (%rdx,%r12,8)

.Lnext:
    incq    %r12
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
