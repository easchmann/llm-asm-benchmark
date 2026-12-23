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
    
    cmp $0, %rdi
    jle .L_end
    
    xor %r8, %r8        # i = 0
    
.L_outer_loop:
    cmp %r8, %rdi
    jge .L_end
    
    # m = 1.0
    movsd .L_one(%rip), %xmm8
    
    # Inner loop: ii from i-1 to i+1
    mov %r8, %r9        # ii = i - 1
    sub $1, %r9
    
.L_inner_loop:
    cmp %r8, %r9
    jg .L_inner_loop_end
    
    # Compute Q(ii+1, PRES) - Q(ii-1, PRES)
    # Q(i, v) = q[7 * (i + 3) + v]
    
    mov %r9, %r10
    add $4, %r10        # ii + 1 + 3
    imul $56, %r10      # 7 * 8 bytes
    add $32, %r10       # PRES = 4, offset = 4 * 8 = 32
    movsd (%rsi, %r10), %xmm0
    
    mov %r9, %r10
    add $2, %r10        # ii - 1 + 3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm1
    
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm2  # dp in xmm2
    
    # Compute Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %r9, %r10
    add $5, %r10        # ii + 2 + 3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm0
    
    mov %r9, %r10
    add $1, %r10        # ii - 2 + 3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm1
    
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm3  # dp2 in xmm3
    
    # ad = |dp|
    movsd %xmm2, %xmm4
    xorpd %xmm5, %xmm5
    subsd %xmm4, %xmm5  # -dp
    cmpltsd %xmm5, %xmm4  # xmm4: -1 if dp < 0, 0 otherwise
    movsd %xmm2, %xmm6
    andpd %xmm4, %xmm5  # select -dp if negative
    andnpd %xmm4, %xmm6  # select dp if positive
    orpd %xmm5, %xmm6
    movsd %xmm6, %xmm4  # ad in xmm4
    
    # ad2 = |dp2|
    movsd %xmm3, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6  # -dp2
    cmpltsd %xmm6, %xmm5  # xmm5: -1 if dp2 < 0, 0 otherwise
    movsd %xmm3, %xmm7
    andpd %xmm5, %xmm6  # select -dp2 if negative
    andnpd %xmm5, %xmm7  # select dp2 if positive
    orpd %xmm6, %xmm7
    movsd %xmm7, %xmm5  # ad2 in xmm5
    
    # beta = ad / max(ad2, 1e-99)
    movsd .L_1e99(%rip), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm4, %xmm7
    divsd %xmm6, %xmm7  # beta in xmm7
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov %r9, %r10
    add $3, %r10
    imul $56, %r10
    add $40, %r10       # GAMC = 5, offset = 40
    movsd (%rsi, %r10), %xmm6
    
    mov %r9, %r10
    add $3, %r10
    imul $56, %r10
    add $32, %r10       # PRES = 4, offset = 32
    movsd (%rsi, %r10), %xmm1
    
    mulsd %xmm1, %xmm6
    movsd %xmm4, %xmm1
    divsd %xmm6, %xmm1  # z in xmm1
    
    # f = (0.85 - beta) / 0.1
    movsd .L_0p85(%rip), %xmm2
    subsd %xmm7, %xmm2
    movsd .L_0p1(%rip), %xmm3
    divsd %xmm3, %xmm2
    
    # f = min(f, 1.0)
    movsd .L_one(%rip), %xmm3
    minsd %xmm3, %xmm2
    
    # f = max(f, 0.0)
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2  # f in xmm2
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %r9, %r10
    add $4, %r10        # ii + 1 + 3
    imul $56, %r10
    add $8, %r10        # VELX = 1, offset = 8
    movsd (%rsi, %r10), %xmm3
    
    mov %r9, %r10
    add $2, %r10        # ii - 1 + 3
    imul $56, %r10
    add $8, %r10
    movsd (%rsi, %r10), %xmm4
    
    cmpltsd %xmm4, %xmm3  # xmm3: -1 if Q(ii+1, VELX) < Q(ii-1, VELX), 0 otherwise
    movsd %xmm3, %xmm0   # Move mask to xmm0 for blendvpd
    
    # fz = (0.75 - z) / 0.5
    movsd .L_0p75(%rip), %xmm5
    subsd %xmm1, %xmm5
    movsd .L_0p5(%rip), %xmm6
    divsd %xmm6, %xmm5
    
    # fz = min(fz, 1.0)
    movsd .L_one(%rip), %xmm6
    minsd %xmm6, %xmm5  # fz in xmm5
    
    # f = max(f, fz)
    maxsd %xmm5, %xmm2  # xmm2 = max(f, fz)
    
    # Now: if condition was true, use xmm2; if false, use 1.0
    # xmm0 has the mask: -1 if true, 0 if false
    movsd .L_one(%rip), %xmm1
    blendvpd %xmm0, %xmm2, %xmm1  # xmm1 = condition ? xmm2 : xmm1
    movsd %xmm1, %xmm2
    
    # m = min(m, f)
    minsd %xmm2, %xmm8
    
    inc %r9
    jmp .L_inner_loop
    
.L_inner_loop_end:
    # flat[i] = m
    mov %r8, %r10
    movsd %xmm8, (%rdx, %r10, 8)
    
    inc %r8
    jmp .L_outer_loop
    
.L_end:
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.L_one: .double 1.0
.L_0p1: .double 0.1
.L_0p5: .double 0.5
.L_0p75: .double 0.75
.L_0p85: .double 0.85
.L_1e99: .double 1e-99
