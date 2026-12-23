.globl spark_flattening
spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    push rbp
    mov rbp, rsp
    push r12
    push r13
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = q
    # rdx = flat (already in rdx)
    
    xor r8, r8          # r8 = i (outer loop counter)
    
.Louter_loop:
    cmp r8, r12
    jge .Lend
    
    # Initialize m = 1.0
    movsd xmm0, [rip + .Lone]  # xmm0 = 1.0 (m)
    
    # Inner loop: ii = i-1, i, i+1
    mov r9, r8
    sub r9, 1           # r9 = ii = i-1
    
    mov r10, 3          # r10 = inner loop counter (3 iterations)
    
.Linner_loop:
    test r10, r10
    jz .Linner_done
    
    # Compute base offset: 56 * ii
    mov rax, r9
    imul rax, 56        # rax = 56 * ii
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movsd xmm1, [r13 + rax + 256]  # xmm1 = Q(ii+1, PRES)
    movsd xmm2, [r13 + rax + 144]  # xmm2 = Q(ii-1, PRES)
    subsd xmm1, xmm2    # xmm1 = dp
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movsd xmm3, [r13 + rax + 312]  # xmm3 = Q(ii+2, PRES)
    movsd xmm4, [r13 + rax + 88]   # xmm4 = Q(ii-2, PRES)
    subsd xmm3, xmm4    # xmm3 = dp2
    
    # ad = abs(dp)
    movsd xmm5, xmm1
    andpd xmm5, [rip + .Lmask_abs]  # xmm5 = ad
    
    # ad2 = abs(dp2)
    movsd xmm6, xmm3
    andpd xmm6, [rip + .Lmask_abs]  # xmm6 = ad2
    
    # beta = ad / max(ad2, 1e-99)
    movsd xmm7, [rip + .Lmin_denom]  # xmm7 = 1e-99
    maxsd xmm7, xmm6    # xmm7 = max(ad2, 1e-99)
    movsd xmm8, xmm5
    divsd xmm8, xmm7    # xmm8 = beta
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movsd xmm9, [r13 + rax + 208]   # xmm9 = Q(ii, GAMC)
    movsd xmm10, [r13 + rax + 200]  # xmm10 = Q(ii, PRES)
    mulsd xmm9, xmm10   # xmm9 = Q(ii, GAMC) * Q(ii, PRES)
    movsd xmm11, xmm5
    divsd xmm11, xmm9   # xmm11 = z
    
    # f = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
    movsd xmm12, [rip + .L085]  # xmm12 = 0.85
    subsd xmm12, xmm8   # xmm12 = 0.85 - beta
    
    movsd xmm13, [rip + .L010]  # xmm13 = 0.1
    divsd xmm12, xmm13  # xmm12 = f (before clamping)
    
    # Clamp f to [0, 1]
    movsd xmm14, [rip + .Lone]
    minsd xmm12, xmm14  # f = min(f, 1.0)
    xorpd xmm14, xmm14
    maxsd xmm12, xmm14  # f = max(f, 0.0)
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    movsd xmm13, [r13 + rax + 232]  # xmm13 = Q(ii+1, VELX)
    movsd xmm14, [r13 + rax + 120]  # xmm14 = Q(ii-1, VELX)
    
    comisd xmm13, xmm14
    jb .Lif_true
    
    # Velocity not decreasing: f = 1.0
    movsd xmm12, [rip + .Lone]
    jmp .Lif_end
    
.Lif_true:
    # Velocity decreasing: compute fz = clamp((0.75 - z) / (0.75 - 0.25), 0, 1)
    movsd xmm14, [rip + .L075]  # xmm14 = 0.75
    subsd xmm14, xmm11  # xmm14 = 0.75 - z
    
    movsd xmm15, [rip + .L050]  # xmm15 = 0.5
    divsd xmm14, xmm15  # xmm14 = fz (before clamping)
    
    # Clamp fz to [0, 1]
    movsd xmm13, [rip + .Lone]
    minsd xmm14, xmm13  # fz = min(fz, 1.0)
    xorpd xmm13, xmm13
    maxsd xmm14, xmm13  # fz = max(fz, 0.0)
    
    # f = max(f, fz)
    maxsd xmm12, xmm14
    
.Lif_end:
    # m = min(m, f)
    minsd xmm0, xmm12
    
    # Move to next ii
    inc r9
    dec r10
    jmp .Linner_loop
    
.Linner_done:
    # Store m in flat[i]
    movsd [rdx + r8*8], xmm0
    
    # Next i
    inc r8
    jmp .Louter_loop
    
.Lend:
    pop r13
    pop r12
    pop rbp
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
