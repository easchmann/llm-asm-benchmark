# spark_shockdetect.S
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# AT&T syntax, System V calling convention

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Arguments:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rcx = shock

    # We'll copy n into r15, q into r12, shock into r13
    movq    %rdi, %r15          # n
    movq    %rsi, %r12          # q base
    movq    %rcx, %r13          # shock base

    # Store tiny in a callee-saved register (xmm6) — we must save/restore
    # We use xmm6 for tiny, xmm7 for 0.1, xmm8 for 0.5, xmm9 for 1.0, etc.
    # For callee-saved XMM registers: xmm6–xmm15 on SysV.
    movsd   %xmm0, -8(%rbp)     # tiny in local slot

    # Load constants
    movsd   .LC0(%rip), %xmm6   # 0.5
    movsd   .LC1(%rip), %xmm7   # 0.1
    movsd   .LC2(%rip), %xmm8   # 1.0  (if needed)

    # Loop over i = 0 .. n-1
    xorl    %ebx, %ebx          # i = 0 (also 64-bit zero extend)
    cmpq    %r15, %rbx
    jge     .Lend

.Lloop:
    # Compute base indices for cell i-1, i, i+1 (q layout 7 doubles per cell)
    # q[7*(i+1)+v], so 
    #   cell index=i-1 => offset = 7*(i) + v
    #   cell index=i   => offset = 7*(i+1) + v
    #   cell index=i+1 => offset = 7*(i+2) + v
    # We'll compute pointers to each of these cells: p_prev, p_cur, p_next

    # For 7 doubles per cell, multiply i by 7 twice for neighbors
    movq    %rbx, %rax          # i
    imulq   $7, %rax, %rax      # 7*i (for prev)
    movq    %rax, %rcx          # save for later
    leaq    (%r12,%rax,8), %r9  # p_prev = q + 7*i*8

    addq    $7, %rax            # 7*(i+1)
    leaq    (%r12,%rax,8), %r10 # p_cur = q + 7*(i+1)*8

    addq    $7, %rax            # 7*(i+2)
    leaq    (%r12,%rax,8), %r11 # p_next = q + 7*(i+2)*8

    # Now load needed values:
    # Pressure: index 4 in each cell
    # X-velocity: index 1
    # Density: index 0
    # Gamma: index 5

    # Load pressure_prev, cur, next
    movsd   32(%r9),  %xmm0     # p_prev[4]
    movsd   32(%r10), %xmm1     # p_cur[4]
    movsd   32(%r11), %xmm2     # p_next[4]

    # Compute pressure difference:
    # diff = p_next - p_prev
    subsd   %xmm0, %xmm2        # diff = p_next - p_prev
    movapd  %xmm2, %xmm3        # copy
    andpd   .LC3(%rip), %xmm3   # fabs(diff) using mask
    mulsd   %xmm6, %xmm3        # 0.5 * |p_diff|

    # Find min pressure among p_prev, p_cur, p_next
    movapd  %xmm1, %xmm4        # min = p_cur
    minsd   %xmm0, %xmm4
    minsd   %xmm2, %xmm4
    mulsd   %xmm6, %xmm4        # 0.5 * min_pressure

    # Condition 1: 0.5*|p_diff| >= 0.5*min_pressure
    comisd  %xmm4, %xmm3
    jb      .Lno_shock

    # Second condition:
    # Compute sound speed for each of three cells
    # s = sqrt(gamma * pressure / density), with density replaced by tiny if < tiny

    # Load density and gamma for each cell
    movsd   0(%r9),  %xmm0      # density_prev
    movsd   40(%r9), %xmm1      # gamma_prev
    movsd   32(%r9), %xmm2      # pressure_prev (already have but load again)
    # compute gamma * pressure
    mulsd   %xmm1, %xmm2        # gamma * pressure_prev

    # adjust density: if density < tiny use tiny
    movsd   -8(%rbp), %xmm3     # tiny
    comisd  %xmm3, %xmm0
    jge     .Lden_ok_prev
    movapd  %xmm3, %xmm0
.Lden_ok_prev:
    divsd   %xmm0, %xmm2        # gamma*pressure/density
    sqrtsd  %xmm2, %xmm4        # sqrt => sound speed prev

    # Same for cur
    movsd   0(%r10), %xmm0      # density_cur
    movsd   40(%r10), %xmm1     # gamma_cur
    movsd   32(%r10), %xmm2     # pressure_cur
    mulsd   %xmm1, %xmm2
    comisd  %xmm3, %xmm0
    jge     .Lden_ok_cur
    movapd  %xmm3, %xmm0
.Lden_ok_cur:
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm5        # sound speed cur

    # For next
    movsd   0(%r11), %xmm0      # density_next
    movsd   40(%r11), %xmm1     # gamma_next
    movsd   32(%r11), %xmm2     # pressure_next
    mulsd   %xmm1, %xmm2
    comisd  %xmm3, %xmm0
    jge     .Lden_ok_next
    movapd  %xmm3, %xmm0
.Lden_ok_next:
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm2        # sound speed next

    # Find min of three sound speeds
    movapd  %xmm5, %xmm1        # min = sound_cur
    minsd   %xmm4, %xmm1
    minsd   %xmm2, %xmm1        # min_sound

    # Compute 0.1 * min_sound
    mulsd   %xmm7, %xmm1        # 0.1 * min_sound

    # Compute x-velocity difference: u_next - u_prev
    movsd   8(%r11), %xmm0      # u_next[1]
    movsd   8(%r9),  %xmm2      # u_prev[1]
    subsd   %xmm2, %xmm0        # u_next - u_prev
    mulsd   %xmm6, %xmm0        # 0.5 * (u_next - u_prev)

    # Condition: 0.5*(u_next - u_prev) <= -0.1*min_sound
    # i.e., diff <= -threshold
    movapd  %xmm1, %xmm3
    xorpd   .LC4(%rip), %xmm3   # negative of threshold
    comisd  %xmm3, %xmm0        # compare diff vs -threshold
    jg      .Lno_shock

    # Both conditions hold => shock
    movq    $1, (%r13,%rbx,8)
    jmp     .Lnext_i

.Lno_shock:
    movq    $0, (%r13,%rbx,8)

.Lnext_i:
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lloop

.Lend:
    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0: .double 0.5
.LC1: .double 0.1
.LC2: .double 1.0
.LC3: .quad 0x7fffffffffffffff   # abs mask for double
.LC4: .quad 0x8000000000000000   # sign bit mask for negate

.size spark_shockdetect, .-spark_shockdetect
