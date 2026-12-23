    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat
    
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp               # align stack to 16 bytes

    # We'll use:
    #   rdi = n (kept)
    #   rsi = q
    #   rdx = flat
    #   r8  = current cell index i (0..n-1)
    #   r9  = temp pointer for q
    #   r10 = inner loop counter j
    #   r11 = temp for addressing
    #   rax = temporary

    xorl %r8d, %r8d             # i = 0

.Louter_loop:
    cmp %rdi, %r8
    jge .Ldone

    # Initialize m = 1.0 (double)
    movsd .Lone(%rip), %xmm15   # m = 1.0

    # Inner loop for j = i-1, i, i+1
    leaq -1(%r8), %r10          # j = i-1
    jmp .Linner_entry

.Linner_loop:
    # Process cell j: compute f and update m
    # p[j+1] = q[7*(j+4) + 4] (pressure index = 4)
    # p[j-1] = q[7*(j+2) + 4]
    # p[j+2] = q[7*(j+5) + 4]
    # p[j-2] = q[7*(j+1) + 4]
    # gamma[j] = q[7*(j+3) + 5] (gamma index = 5)
    # u[j+1] = q[7*(j+4) + 1] (x-velocity index = 1)
    # u[j-1] = q[7*(j+2) + 1]

    # Compute addresses:
    # cell_base = q + 7*(j+3)*8
    # For p[j+1]: offset = 7*4+4 = 32 doubles
    # p[j-1]: offset = 7*2+4 = 18
    # p[j+2]: offset = 7*5+4 = 39
    # p[j-2]: offset = 7*1+4 = 11
    # gamma[j]: offset = 7*3+5 = 26
    # u[j+1]: offset = 7*4+1 = 29
    # u[j-1]: offset = 7*2+1 = 15

    # Compute base pointer for cell j
    movq %r10, %rax
    addq $3, %rax               # j+3
    imulq $7, %rax              # 7*(j+3)
    leaq (%rsi,%rax,8), %r9     # r9 = q + 7*(j+3)*8

    # Load p[j+1] = *(r9 + 32*8)
    movsd 256(%r9), %xmm0       # p[j+1]
    # Load p[j-1] = *(r9 - 14*8) because offset 18 vs 32 difference = -14 doubles
    movsd -112(%r9), %xmm1      # p[j-1]  (18-32 = -14 doubles)

    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   # absolute value

    # Load p[j+2] = *(r9 + 39*8) = +56*8 from base? Actually offset diff = 39-32=7 => +56 bytes
    movsd 56(%r9), %xmm2        # p[j+2] (offset 39 vs 32: +7 doubles)
    # Load p[j-2] = *(r9 - 7*8) because 11 vs 32 diff = -21 doubles => -168 bytes
    movsd -168(%r9), %xmm3      # p[j-2] (offset 11 vs 32: -21 doubles)

    # d2 = |p[j+2] - p[j-2]|
    subsd %xmm3, %xmm2
    andpd .Labsmask(%rip), %xmm2

    # beta = d1 / max(d2, 1e-99)
    movsd .L1e99(%rip), %xmm4   # 1e-99
    maxsd %xmm4, %xmm2
    divsd %xmm2, %xmm0          # xmm0 = beta

    # z = d1 / (gamma[j] * p[j])
    # Load gamma[j]
    movsd -48(%r9), %xmm5       # gamma[j] offset 26 vs 32 = -6 doubles => -48 bytes
    # Load p[j]
    movsd (%r9), %xmm6          # p[j] offset = 4? wait base is cell j → p[j] at offset 4*8 = 32 bytes? No:
    # Actually base = q + 7*(j+3)*8, so p[j] is at offset (4)*8 within the cell, so 32 bytes.
    # But we already have base, so p[j] = 32(%r9) because 4 indices * 8 bytes.
    movsd 32(%r9), %xmm6
    mulsd %xmm6, %xmm5          # gamma[j]*p[j]
    divsd %xmm5, %xmm0          # xmm0 now = z? Wait we used xmm0 for beta, but we need d1 again.
    # Careful: we clobbered xmm0. Better approach: compute d1 twice or save.

    # Let's restructure: better to compute d1 and keep it in xmm7
    # Actually we already have d1 in xmm0 before division for beta, but we overwrote.
    # Simpler: recompute d1 later. Or store it on stack. Let's do clean: 
    # We'll recompute d1 from q values.

    # Start over for z:
    # Recompute d1
    movsd 256(%r9), %xmm0       # p[j+1]
    movsd -112(%r9), %xmm1      # p[j-1]
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   # d1

    movsd .L1e99(%rip), %xmm4   # load 1e-99 again
    movsd 56(%r9), %xmm2        # p[j+2]
    movsd -168(%r9), %xmm3      # p[j-2]
    subsd %xmm3, %xmm2
    andpd .Labsmask(%rip), %xmm2
    maxsd %xmm4, %xmm2
    divsd %xmm2, %xmm0          # xmm0 = beta again

    # Save beta in xmm8
    movapd %xmm0, %xmm8

    # Compute z = d1 / (gamma[j] * p[j])
    # Recompute d1 for z
    movsd 256(%r9), %xmm0       # p[j+1]
    movsd -112(%r9), %xmm1      # p[j-1]
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   # d1

    movsd -48(%r9), %xmm5       # gamma[j]
    movsd 32(%r9), %xmm6        # p[j]
    mulsd %xmm6, %xmm5
    divsd %xmm5, %xmm0          # xmm0 = z

    # Now compute f
    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd .Lc85(%rip), %xmm1    # 0.85
    subsd %xmm8, %xmm1          # 0.85 - beta
    movsd .Lc10(%rip), %xmm2    # 0.10 (0.85-0.75)
    divsd %xmm2, %xmm1          # (0.85 - beta)/0.10

    # min(1, that)
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm1
    # max(0, that)
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm1          # xmm1 = f0

    # Check u[j+1] < u[j-1]
    movsd 224(%r9), %xmm2       # u[j+1] = offset 29*8 = 232 bytes? Wait 29*8=232, but base has offset 7*3*8 = 168, so relative = 232-168=64 bytes? Let's compute:
    # base = q + 7*(j+3)*8, offset to u[j+1] = (7*(j+4)+1)*8 = (7j+29)*8
    # base = (7j+21)*8, so relative = (7j+29 - (7j+21))*8 = 8*8 = 64
    movsd 64(%r9), %xmm2        # u[j+1]
    movsd -128(%r9), %xmm3      # u[j-1] = relative = (7*(j+2)+1)*8 - base = (7j+15 - (7j+21))*8 = -6*8 = -48? Wait compute:
    # u[j-1]: index = 7*(j+2)+1 = 7j+15, base = 7j+21 => diff = -6 doubles => -48 bytes
    movsd -128(%r9), %xmm3      # This is -128? Let's just use -48
    # Correct: -6*8 = -48
    movsd -48(%r9), %xmm3       # but this overlaps gamma! Actually need to check.
    # Better to compute explicitly: q[7*(j+2)+1] = q[7j+14+1] = q[7j+15]
    # base = q[7j+21] → offset = (7j+15 - (7j+21))*8 = -6*8 = -48
    # So u[j-1] at -48(%r9) – but that's the same as gamma[j]? No, gamma[j] is at 26, which is +5 doubles from 21, so offset = (26-21)*8=40 bytes. So u[j-1] at -48 is different.
    movsd -48(%r9), %xmm3       # u[j-1]

    # Compare u[j+1] < u[j-1]
    ucomisd %xmm3, %xmm2        # compare u[j+1] vs u[j-1]
    jae .Lno_ufix

    # u[j+1] < u[j-1]
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd .Lc75(%rip), %xmm4    # 0.75
    subsd %xmm0, %xmm4          # 0.75 - z
    movsd .Lc50(%rip), %xmm5    # 0.50
    divsd %xmm5, %xmm4          # (0.75 - z)/0.50

    movsd .Lone(%rip), %xmm6
    minsd %xmm6, %xmm4          # min(1, that)
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm4          # max(0, that) – actually spec says max(f, ...) where f already max(0,..), but we can just max with current f
    maxsd %xmm1, %xmm4          # max(f0, this) → xmm4 = updated f
    jmp .Lafter_fix

.Lno_ufix:
    movsd .Lone(%rip), %xmm4    # f = 1

.Lafter_fix:
    # m = min(m, f) – xmm15 holds current m
    minsd %xmm4, %xmm15

    # Next j
    incq %r10

.Linner_entry:
    leaq 1(%r8), %rax           # i+1
    cmp %rax, %r10
    jle .Linner_loop

    # Store flat[i] = m
    movsd %xmm15, (%rdx,%r8,8)

    # Next i
    incq %r8
    jmp .Louter_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .double 1.0
.L1e99:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc50:
    .double 0.50
.Lc10:
    .double 0.10

    .size spark_flattening, .-spark_flattening
