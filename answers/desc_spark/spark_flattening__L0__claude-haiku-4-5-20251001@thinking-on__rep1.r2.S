.globl spark_flattening
spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q
    # rdx = flat (already in rdx)
    
    xorq %r8, %r8          # r8 = i (outer loop counter)
    
.Louter_loop:
    cmpq %r12, %r8
    jge .Lend
    
    # Initialize m = 1.0
    movsd .Lone(%rip), %xmm0  # xmm0 = 1.0 (m)
    
    # Inner loop: ii = i-1, i, i+1
    movq %r8, %r9
    subq $1, %r9           # r9 = ii = i-1
    
    movq $3, %r10          # r10 = inner loop counter (3 iterations)
    
.Linner_loop:
    testq %r10, %r10
    jz .Linner_done
    
    # Compute base offset: 56 * ii
    movq %r9, %rax
    imulq $56, %rax        # rax = 56 * ii
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movsd 256(%r13, %rax), %xmm1  # xmm1 = Q(ii+1, PRES)
    movsd 144(%r13, %rax), %xmm2  # xmm2 = Q(ii-1, PRES)
    subsd %xmm2, %xmm1    # xmm1 = dp
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movsd 312(%r13, %rax), %xmm3  # xmm3 = Q(ii+2, PRES)
    movsd 88(%r13, %rax), %xmm4   # xmm4 = Q(ii-2, PRES)
    subsd %xmm4, %xmm3    # xmm3 = dp2
    
    # ad = abs(dp)
    movsd %xmm1, %xmm5
    andpd .Lmask_abs(%rip), %xmm5  # xmm5 = ad
    
    # ad2 = abs(dp2)
    movsd %xmm3, %xmm6
    andpd .Lmask_abs(%rip), %xmm6  # xmm6 = ad2
    
    # beta = ad / max(ad2, 1e-99)
    movsd .Lmin_denom(%rip), %xmm7  # xmm7 = 1e-99
    maxsd %xmm6, %xmm7    # xmm7 = max(ad2, 1e-99)
    movsd %xmm5, %xmm8
    divsd %xmm7, %xmm8    # xmm8 = beta
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movsd 208(%r13, %rax), %xmm9   # xmm9 = Q(ii, GAMC)
    movsd 200(%r13, %rax), %xmm10  # xmm10 = Q(ii, PRES)
    mulsd %xmm10, %xmm9   # xmm9 = Q(ii, GAMC) * Q(ii, PRES)
    movsd %xmm5, %xmm11
    divsd %xmm9, %xmm11   # xmm11 = z
    
    # f = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
    movsd .L085(%rip), %xmm12  # xmm12 = 0.85
    subsd %xmm8, %xmm12   # xmm12 = 0.85 - beta
    
    movsd .L010(%rip), %xmm13  # xmm13 = 0.1
    divsd %xmm13, %xmm12  # xmm12 = f (before clamping)
    
    # Clamp f to [0, 1]
    movsd .Lone(%rip), %xmm14
    minsd %xmm14, %xmm12  # f = min(f, 1.0)
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm12  # f = max(f, 0.0)
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    movsd 232(%r13, %rax), %xmm13  # xmm13 = Q(ii+1, VELX)
    movsd 120(%r13, %rax), %xmm14  # xmm14 = Q(ii-1, VELX)
    
    comisd %xmm14, %xmm13
    jb .Lif_true
    
    # Velocity not decreasing: f = 1.0
    movsd .Lone(%rip), %xmm12
    jmp .Lif_end
    
.Lif_true:
    # Velocity decreasing: compute fz = clamp((0.75 - z) / (0.75 - 0.25), 0, 1)
    movsd .L075(%rip), %xmm14  # xmm14 = 0.75
    subsd %xmm11, %xmm14  # xmm14 = 0.75 - z
    
    movsd .L050(%rip), %xmm15  # xmm15 = 0.5
    divsd %xmm15, %xmm14  # xmm14 = fz (before clamping)
    
    # Clamp fz to [0, 1]
    movsd .Lone(%rip), %xmm13
    minsd %xmm13, %xmm14  # fz = min(fz, 1.0)
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm14  # fz = max(fz, 0.0)
    
    # f = max(f, fz)
    maxsd %xmm14, %xmm12
    
.Lif_end:
    # m = min(m, f)
    minsd %xmm12, %xmm0
    
    # Move to next ii
    incq %r9
    decq %r10
    jmp .Linner_loop
    
.Linner_done:
    # Store m in flat[i]
    movsd %xmm0, (%rdx, %r8, 8)
    
    # Next i
    incq %r8
    jmp .Louter_loop
    
.Lend:
    popq %r13
    popq %r12
    popq %rbp
    ret

.section .rodata
.Lone:
    .double 1.0
.Lmin_denom:
    .double 1e-99
.L085:
    .double 0.85
.L075:
    .double 0.75
.L010:
    .double 0.1
.L050:
    .double 0.5
.Lmask_abs:
    .quad 0x7fffffffffffffff
