    .text
    .globl spark_shockdetect
spark_shockdetect:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   xmm0 = tiny (in lower double)
    #   rdx = shock

    # Save callee-saved registers we use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx           # Alignment placeholder

    # Set up constants
    movsd   %xmm0, %xmm8   # tau = tiny
    movsd   %xmm8, %xmm0   # keep tau in xmm8, xmm0 for temp

    # We'll use:
    #   %rax  = loop counter / index i
    #   %rbx  = pointer offset for q
    #   %rcx  = pointer to current cell's pressure index
    #   %rdx  = pointer to shock array
    #   %r8   = n (stored)
    #   %r9   = base pointer for q

    mov     %rdi, %r8      # n
    mov     %rsi, %r9      # q base
    mov     %rdx, %r10     # shock base

    # Pre-compute constants in xmm registers
    xorps   %xmm11, %xmm11        # zero
    movsd   .Lhalf(%rip), %xmm12  # 0.5
    movsd   .Lzero(%rip), %xmm13  # 0.0
    movsd   .Lone(%rip), %xmm14   # 1.0
    movsd   .Lminuszero(%rip), %xmm15  # -0.0

    # Outer loop over i = 0 to n-1
    xor     %eax, %eax            # i = 0
.Lloop:
    cmp     %r8, %rax             # if i >= n, exit
    jge     .Ldone

    # Compute pointers for i-1, i, i+1
    lea     1(%rax), %rbx         # i+1
    lea     -1(%rax), %rcx        # i-1

    # Check boundary: if i=0, use i-1=0; if i=n-1, use i+1=n (guard cells)
    # For i-1: if i==0, use index 0
    test    %rax, %rax            # i == 0?
    jnz     .Lno_left
    xor     %rcx, %rcx            # use cell 0
.Lno_left:
    # For i+1: if i==n-1, use index n (guard index n+1? Actually cell n)
    mov     %rbx, %r11
    cmp     %r8, %rbx             # if i+1 >= n then use i (or n-1?)
    jl      .Lno_right
    lea     -1(%r8), %r11         # use cell n-1 (or n for guard)
    # Actually for guard: cell index n should be valid, but we only have n+2 cells 0..n+1, cell n is valid
    # So better: use i+1 always (cell n is valid)
    mov     %rbx, %r11
.Lno_right:

    # We need q[7*(j)+idx]
    # For i: index 7*i
    # q[7*(i-1)] = q[7*(rcx)], etc.

    # Load density, velocity, pressure, gamma for i-1, i, i+1
    # We'll need:
    #   rho_im1, u_im1, p_im1, gamma_im1
    #   rho_i,   u_i,   p_i,   gamma_i
    #   rho_ip1, u_ip1, p_ip1, gamma_ip1

    # Use xmm0-xmm7 for storage
    # 0: rho_i-1, 1: u_i-1, 2: p_i-1, 3: gamma_i-1
    # 4: rho_i,   5: u_i,   6: p_i,   7: gamma_i
    # 8: rho_i+1, 9: u_i+1, 10: p_i+1, 11: gamma_i+1

    # Load i-1 (index rcx)
    mov     %rcx, %rbx
    imul    $7, %rbx, %rbx
    movsd    (%r9,%rbx,8), %xmm0      # rho_i-1
    movsd   8(%r9,%rbx,8), %xmm1      # u_i-1
    movsd   32(%r9,%rbx,8), %xmm2     # p_i-1 (index 4)
    movsd   40(%r9,%rbx,8), %xmm3     # gamma_i-1 (index 5)

    # Load i (index rax)
    mov     %rax, %rbx
    imul    $7, %rbx, %rbx
    movsd    (%r9,%rbx,8), %xmm4      # rho_i
    movsd   8(%r9,%rbx,8), %xmm5      # u_i
    movsd   32(%r9,%rbx,8), %xmm6     # p_i
    movsd   40(%r9,%rbx,8), %xmm7     # gamma_i

    # Load i+1 (index r11)
    mov     %r11, %rbx
    imul    $7, %rbx, %rbx
    movsd    (%r9,%rbx,8), %xmm8      # rho_i+1
    movsd   8(%r9,%rbx,8), %xmm9      # u_i+1
    movsd   32(%r9,%rbx,8), %xmm10    # p_i+1
    movsd   40(%r9,%rbx,8), %xmm11    # gamma_i+1

    # Compute p_min = min(p_im1, p_i, p_ip1)
    movsd   %xmm2, %xmm0              # p_min = p_i-1 (temporarily)
    minsd   %xmm6, %xmm0              # min(p_im1, p_i)
    minsd   %xmm10, %xmm0             # min(..., p_ip1)

    # Compute c for each cell: c = sqrt(gamma * p / max(rho, tau))
    # We'll compute c_im1, c_i, c_ip1 in xmm12, xmm13, xmm14

    # c_im1
    movsd   %xmm8, %xmm13             # tau
    maxsd   %xmm0, %xmm13             # max(rho_im1, tau)
    movsd   %xmm3, %xmm14             # gamma_im1
    mulsd   %xmm2, %xmm14             # gamma * p
    divsd   %xmm13, %xmm14
    sqrtsd  %xmm14, %xmm12            # c_im1

    # c_i
    movsd   %xmm8, %xmm13             # tau
    maxsd   %xmm4, %xmm13             # max(rho_i, tau)
    movsd   %xmm7, %xmm14             # gamma_i
    mulsd   %xmm6, %xmm14             # gamma * p
    divsd   %xmm13, %xmm14
    sqrtsd  %xmm14, %xmm13            # c_i

    # c_ip1
    movsd   %xmm8, %xmm14             # tau
    maxsd   %xmm8, %xmm14             # max(rho_ip1, tau)
    movsd   %xmm11, %xmm15            # gamma_ip1
    mulsd   %xmm10, %xmm15            # gamma * p
    divsd   %xmm14, %xmm15
    sqrtsd  %xmm15, %xmm14            # c_ip1

    # c_min = min(c_im1, c_i, c_ip1)
    movsd   %xmm12, %xmm0             # c_min = c_im1
    minsd   %xmm13, %xmm0
    minsd   %xmm14, %xmm0

    # D_i = 0.5 * (u_ip1 - u_im1)
    movsd   %xmm9, %xmm1              # u_ip1
    subsd   %xmm1, %xmm1              # (u_ip1 - u_im1) ? actually need u_ip1 - u_im1
    # Better:
    movsd   %xmm9, %xmm15
    subsd   %xmm1, %xmm15             # u_ip1 - u_im1
    mulsd   %xmm12, %xmm15            # * 0.5 -> D_i

    # G_i = |0.5 * (p_ip1 - p_im1)|
    movsd   %xmm10, %xmm1
    subsd   %xmm2, %xmm1              # p_ip1 - p_im1
    mulsd   %xmm12, %xmm1             # * 0.5
    andpd   .Labsmask(%rip), %xmm1    # abs

    # Condition: G_i >= 0.5 * p_min  AND  D_i <= -0.1 * c_min
    # Compute check1: 0.5 * p_min
    movsd   %xmm0, %xmm14             # c_min stored? Actually use xmm0 for check now?
    # Let's store c_min in xmm14 temporarily
    movsd   %xmm0, %xmm14             # c_min

    # 0.5 * p_min
    movsd   %xmm0, %xmm15             # p_min? but xmm0 currently has c_min?
    # Recompute: p_min is in xmm0? No, we used xmm0 for c_min.
    # Let's restore p_min from earlier? We have p_min in xmm0 before we used it for c_min.
    # We'll recompute p_min quickly:
    movsd   %xmm2, %xmm0
    minsd   %xmm6, %xmm0
    minsd   %xmm10, %xmm0

    mulsd   %xmm12, %xmm0             # 0.5 * p_min
    comisd  %xmm1, %xmm0              # compare G_i vs 0.5*p_min
    ja      .Lnot_shock              # if G_i < 0.5*p_min -> not shock
    # Actually we need >=, so if below then no
    # If G_i >= 0.5*p_min, continue; else jump

    # Condition 2: D_i <= -0.1 * c_min
    # Compute -0.1 * c_min
    movsd   .Lminus01(%rip), %xmm0    # -0.1
    mulsd   %xmm14, %xmm0             # -0.1 * c_min
    comisd  %xmm15, %xmm0             # compare D_i vs -0.1*c_min
    # We want D_i <= -0.1*c_min, i.e., D_i <= xmm0
    # So if D_i <= xmm0, set 1 else 0
    ja      .Lnot_shock              # if D_i > -0.1*c_min -> not shock

    # It's a shock
    movq    $1, (%r10,%rax,8)
    jmp     .Lnext

.Lnot_shock:
    movq    $0, (%r10,%rax,8)

.Lnext:
    inc     %rax
    jmp     .Lloop

.Ldone:
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .rodata
    .align 8
.Lhalf:      .double 0.5
.Lzero:      .double 0.0
.Lone:       .double 1.0
.Lminuszero: .double 0.0  # not used
.Lminus01:   .double -0.1
.Labsmask:   .quad 0x7FFFFFFFFFFFFFFF
