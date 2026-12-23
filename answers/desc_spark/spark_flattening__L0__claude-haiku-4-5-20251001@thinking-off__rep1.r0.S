.globl spark_flattening
.type spark_flattening, @function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 * rdi: n
 * rsi: q
 * rdx: flat
 */

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    cmp $0, %rdi
    jle .L_end
    
    xor %r8, %r8        # i = 0
    
.L_outer_loop:
    cmp %r8, %rdi
    jle .L_end
    
    # m = 1.0
    movsd .L_one(%rip), %xmm8  # m in xmm8
    
    # Inner loop: ii from i-1 to i+1
    mov %r8, %r9        # ii = i - 1
    sub $1, %r9
    
.L_inner_loop:
    cmp $2, %r9
    add %r8, %r9
    cmp %rdi, %r9
    jl .L_inner_loop_end
    sub %r8, %r9
    
    # Compute Q(ii+1, PRES) - Q(ii-1, PRES)
    # Q(i, v) = q[7 * (i + 3) + v]
    # ii+1: 7*(ii+1+3) + PRES = 7*ii + 28 + 4 = 7*ii + 32
    # ii-1: 7*(ii-1+3) + PRES = 7*ii + 14 + 4 = 7*ii + 18
    
    mov %r9, %r10
    add $3, %r10        # ii + 3
    imul $7, %r10
    add $4, %r10        # offset for PRES
    movsd (%rsi, %r10, 8), %xmm0  # Q(ii+1, PRES)
    
    mov %r9, %r10
    add $1, %r10        # ii - 1 + 3 = ii + 2
    imul $7, %r10
    add $4, %r10        # offset for PRES
    movsd (%rsi, %r10, 8), %xmm1  # Q(ii-1, PRES)
    
    subsd %xmm1, %xmm0  # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movsd %xmm0, %xmm2  # save dp in xmm2
    
    # Compute Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %r9, %r10
    add $5, %r10        # ii + 2 + 3 = ii + 5
    imul $7, %r10
    add $4, %r10
    movsd (%rsi, %r10, 8), %xmm0  # Q(ii+2, PRES)
    
    mov %r9, %r10
    add $1, %r10        # ii - 2 + 3 = ii + 1
    imul $7, %r10
    add $4, %r10
    movsd (%rsi, %r10, 8), %xmm1  # Q(ii-2, PRES)
    
    subsd %xmm1, %xmm0  # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movsd %xmm0, %xmm3  # save dp2 in xmm3
    
    # ad = |dp|
    movsd %xmm2, %xmm4
    xorpd %xmm5, %xmm5
    cmpltsd %xmm4, %xmm5
    andpd %xmm4, %xmm5
    movsd %xmm2, %xmm4
    subsd %xmm5, %xmm4
    movsd %xmm4, %xmm5
    # Actually: ad = (dp < 0) ? -dp : dp
    movsd %xmm2, %xmm4
    movsd .L_zero(%rip), %xmm5
    cmpltsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm2, %xmm6
    blendvpd %xmm4, %xmm6, %xmm5  # xmm5 = ad
    movsd %xmm5, %xmm4  # ad in xmm4
    
    # ad2 = |dp2|
    movsd %xmm3, %xmm5
    movsd .L_zero(%rip), %xmm6
    cmpltsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm3, %xmm7
    blendvpd %xmm5, %xmm7, %xmm6  # xmm6 = ad2
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .L_1e99(%rip), %xmm5
    movsd %xmm6, %xmm7
    cmpltsd %xmm5, %xmm6
    blendvpd %xmm6, %xmm5, %xmm7  # max(ad2, 1e-99) in xmm7
    movsd %xmm4, %xmm5
    divsd %xmm7, %xmm5  # beta in xmm5
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov %r9, %r10
    add $3, %r10        # ii + 3
    imul $7, %r10
    add $5, %r10        # offset for GAMC
    movsd (%rsi, %r10, 8), %xmm6  # Q(ii, GAMC)
    
    mov %r9, %r10
    add $3, %r10        # ii + 3
    imul $7, %r10
    add $4, %r10        # offset for PRES
    movsd (%rsi, %r10, 8), %xmm7  # Q(ii, PRES)
    
    mulsd %xmm7, %xmm6  # Q(ii, GAMC) * Q(ii, PRES)
    movsd %xmm4, %xmm7
    divsd %xmm6, %xmm7  # z in xmm7
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd .L_0p85(%rip), %xmm0
    subsd %xmm5, %xmm0  # 0.85 - beta
    movsd .L_0p1(%rip), %xmm1  # 0.85 - 0.75 = 0.1
    divsd %xmm1, %xmm0  # f in xmm0
    
    # f = min(f, 1.0)
    movsd .L_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    # f = max(f, 0.0)
    movsd .L_zero(%rip), %xmm1
    maxsd %xmm1, %xmm0  # f in xmm0
    
    # if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %r9, %r10
    add $4, %r10        # ii + 1 + 3 = ii + 4
    imul $7, %r10
    add $1, %r10        # offset for VELX
    movsd (%rsi, %r10, 8), %xmm1  # Q(ii+1, VELX)
    
    mov %r9, %r10
    add $2, %r10        # ii - 1 + 3 = ii + 2
    imul $7, %r10
    add $1, %r10        # offset for VELX
    movsd (%rsi, %r10, 8), %xmm2  # Q(ii-1, VELX)
    
    cmpltsd %xmm2, %xmm1  # xmm1 = (Q(ii+1, VELX) < Q(ii-1, VELX)) ? all 1s : 0
    
    # If true:
    # fz = (0.75 - z) / (0.75 - 0.25)
    movsd .L_0p75(%rip), %xmm3
    subsd %xmm7, %xmm3  # 0.75 - z
    movsd .L_0p5(%rip), %xmm4  # 0.75 - 0.25 = 0.5
    divsd %xmm4, %xmm3  # fz in xmm3
    
    # fz = min(fz, 1.0)
    movsd .L_one(%rip), %xmm4
    minsd %xmm4, %xmm3
    
    # f = max(f, fz)
    maxsd %xmm3, %xmm0
    
    # Else: f = 1.0
    movsd .L_one(%rip), %xmm4
    blendvpd %xmm1, %xmm4, %xmm0  # if condition, use xmm0 (max), else use 1.0
    
    # This blend is tricky - we need: if (condition) f = max(f, fz) else f = 1.0
    # Let's rethink this
    
    cmpltsd %xmm2, %xmm1
    
    movsd .L_0p75(%rip), %xmm3
    subsd %xmm7, %xmm3
    movsd .L_0p5(%rip), %xmm4
    divsd %xmm4, %xmm3
    minsd .L_one(%rip), %xmm3
    
    movsd %xmm0, %xmm4
    maxsd %xmm3, %xmm4
    
    movsd .L_one(%rip), %xmm2
    blendvpd %xmm1, %xmm4, %xmm2
    movsd %xmm2, %xmm0
    
    # m = min(m, f)
    minsd %xmm0, %xmm8
    
    # Continue inner loop
    inc %r9
    cmp $3, %r9
    jl .L_inner_loop
    
.L_inner_loop_end:
    # flat[i] = m
    mov %r8, %r10
    movsd %xmm8, (%rdx, %r10, 8)
    
    inc %r8
    jmp .L_outer_loop
    
.L_end:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.L_zero: .double 0.0
.L_one: .double 1.0
.L_0p1: .double 0.1
.L_0p5: .double 0.5
.L_0p75: .double 0.75
.L_0p85: .double 0.85
.L_1e99: .double 1e-99
