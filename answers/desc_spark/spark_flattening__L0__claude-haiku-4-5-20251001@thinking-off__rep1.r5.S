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
    # Check if ii <= i + 1
    mov %r9, %r10
    sub %r8, %r10       # r10 = ii - i
    cmp $1, %r10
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
    
    subsd %xmm1, %xmm0  # dp in xmm0
    
    # Compute Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %r9, %r10
    add $5, %r10        # ii + 2 + 3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm2
    
    mov %r9, %r10
    add $1, %r10        # ii - 2 + 3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm3
    
    subsd %xmm3, %xmm2  # dp2 in xmm2
    
    # ad = |dp|
    movsd %xmm0, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    maxsd %xmm4, %xmm3  # ad = max(-dp, dp) in xmm3
    
    # ad2 = |dp2|
    movsd %xmm2, %xmm4
    xorpd %xmm5, %xmm5
    subsd %xmm4, %xmm5
    maxsd %xmm5, %xmm4  # ad2 = max(-dp2, dp2) in xmm4
    
    # beta = ad / max(ad2, 1e-99)
    movsd .L_1e99(%rip), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm3, %xmm6
    divsd %xmm5, %xmm6  # beta in xmm6
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov %r9, %r10
    add $3, %r10
    imul $56, %r10
    add $40, %r10       # GAMC = 5, offset = 40
    movsd (%rsi, %r10), %xmm5
    
    mov %r9, %r10
    add $3, %r10
    imul $56, %r10
    add $32, %r10       # PRES = 4, offset = 32
    movsd (%rsi, %r10), %xmm4
    
    mulsd %xmm4, %xmm5
    movsd %xmm3, %xmm4
    divsd %xmm5, %xmm4  # z in xmm4
    
    # f = (0.85 - beta) / 0.1
    movsd .L_0p85(%rip), %xmm5
    subsd %xmm6, %xmm5
    movsd .L_0p1(%rip), %xmm6
    divsd %xmm6, %xmm5
    
    # f = min(f, 1.0)
    movsd .L_one(%rip), %xmm6
    minsd %xmm6, %xmm5
    
    # f = max(f, 0.0)
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5  # f in xmm5
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %r9, %r10
    add $4, %r10        # ii + 1 + 3
    imul $56, %r10
    add $8, %r10        # VELX = 1, offset = 8
    movsd (%rsi, %r10), %xmm6
    
    mov %r9, %r10
    add $2, %r10        # ii - 1 + 3
    imul $56, %r10
    add $8, %r10
    movsd (%rsi, %r10), %xmm7
    
    ucomisd %xmm7, %xmm6
    jae .L_else_branch   # if Q(ii+1, VELX) >= Q(ii-1, VELX), jump to else
    
    # if branch: compute fz and take max
    movsd .L_0p75(%rip), %xmm7
    subsd %xmm4, %xmm7
    movsd .L_0p5(%rip), %xmm3
    divsd %xmm3, %xmm7
    
    # fz = min(fz, 1.0)
    movsd .L_one(%rip), %xmm3
    minsd %xmm3, %xmm7  # fz in xmm7
    
    # f = max(f, fz)
    maxsd %xmm7, %xmm5
    jmp .L_continue_inner
    
.L_else_branch:
    # else: f = 1.0
    movsd .L_one(%rip), %xmm5
    
.L_continue_inner:
    # m = min(m, f)
    minsd %xmm5, %xmm8
    
    inc %r9
    jmp .L_inner_loop
    
.L_inner_loop_end:
    # flat[i] = m
    mov %r8, %r10
    movsd %xmm8, (%rdx, %r10, 8)
    
    inc %r8
    jmp .L_outer_loop
    
.L_end:
    pop %rbp
    ret

.section .rodata
.L_one: .double 1.0
.L_0p1: .double 0.1
.L_0p5: .double 0.5
.L_0p75: .double 0.75
.L_0p85: .double 0.85
.L_1e99: .double 1e-99
