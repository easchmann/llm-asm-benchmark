# x86-64 assembly implementation of spark_flattening
# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $16, %rsp
    
    # rdi = n, rsi = q, rdx = flat
    test %rdi, %rdi
    jle .done
    
    xor %r8, %r8          # i = 0
    
.cell_loop:
    cmp %r8, %rdi
    jle .done
    
    # Initialize m = 1.0
    movsd .one(%rip), %xmm0  # m = 1.0
    
    # j ranges from i-1 to i+1, but we need cells in range [-3, n+2]
    # So j+3 must be in range [0, n+5]
    mov %r8, %r9
    sub $1, %r9           # j starts at i-1
    
.j_loop:
    cmp $2, %r9
    jg .j_done
    
    # For j in {i-1, i, i+1}
    # cell index to q array index: cell c -> q[7*(c+3)+field]
    
    # Get p[j-2], p[j-1], p[j], p[j+1], p[j+2]
    mov %r9, %r10
    sub $2, %r10
    add $3, %r10          # index into cells = j-2+3 = j+1
    imul $7, %r10
    movsd (%rsi,%r10,8), %xmm1   # rho[j-2] (not needed, but safe)
    movsd 32(%rsi,%r10,8), %xmm5  # p[j-2], offset 4*8
    
    mov %r9, %r10
    sub $1, %r10
    add $3, %r10
    imul $7, %r10
    movsd 32(%rsi,%r10,8), %xmm1  # p[j-1]
    
    mov %r9, %r10
    add $3, %r10
    imul $7, %r10
    movsd 32(%rsi,%r10,8), %xmm2  # p[j]
    movsd 8(%rsi,%r10,8), %xmm11  # u[j]
    movsd 40(%rsi,%r10,8), %xmm10 # gamma[j]
    
    mov %r9, %r10
    add $1, %r10
    add $3, %r10
    imul $7, %r10
    movsd 32(%rsi,%r10,8), %xmm3  # p[j+1]
    movsd 8(%rsi,%r10,8), %xmm12  # u[j+1]
    
    mov %r9, %r10
    add $2, %r10
    add $3, %r10
    imul $7, %r10
    movsd 32(%rsi,%r10,8), %xmm4  # p[j+2]
    
    # Get u[j-1]
    mov %r9, %r10
    sub $1, %r10
    add $3, %r10
    imul $7, %r10
    movsd 8(%rsi,%r10,8), %xmm13  # u[j-1]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm6
    subsd %xmm1, %xmm6
    andpd .absmask(%rip), %xmm6
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    andpd .absmask(%rip), %xmm7
    
    # beta = d1 / max(d2, 1e-99)
    movsd .eps(%rip), %xmm8
    maxsd %xmm8, %xmm7
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9   # beta
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm10, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm6, %xmm12
    divsd %xmm11, %xmm12  # z
    
    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd .coeff85(%rip), %xmm11
    subsd %xmm9, %xmm11   # 0.85 - beta
    movsd .denom(%rip), %xmm14
    divsd %xmm14, %xmm11  # (0.85 - beta) / 0.1
    
    movsd .one(%rip), %xmm14
    minsd %xmm14, %xmm11
    movsd .zero(%rip), %xmm14
    maxsd %xmm14, %xmm11  # f
    
    # Check if u[j+1] < u[j-1]
    comisd %xmm13, %xmm12
    jge .else_branch
    
    # if u[j+1] < u[j-1]:
    movsd .coeff75(%rip), %xmm14
    subsd %xmm12, %xmm14   # 0.75 - z
    movsd .denom2(%rip), %xmm15
    divsd %xmm15, %xmm14   # (0.75 - z) / 0.5
    
    movsd .one(%rip), %xmm15
    minsd %xmm15, %xmm14
    maxsd %xmm11, %xmm14   # f = max(f, min(1, ...))
    movsd %xmm14, %xmm11
    
    jmp .update_m
    
.else_branch:
    # else f = 1
    movsd .one(%rip), %xmm11
    
.update_m:
    # m = min(m, f)
    minsd %xmm11, %xmm0
    
    inc %r9
    cmp %r8, %r9
    jle .j_loop
    
.j_done:
    # Store m in flat[i]
    movsd %xmm0, (%rdx,%r8,8)
    
    inc %r8
    jmp .cell_loop
    
.done:
    add $16, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.zero:    .double 0.0
.one:     .double 1.0
.eps:     .double 1e-99
.coeff85: .double 0.85
.coeff75: .double 0.75
.denom:   .double 0.1
.denom2:  .double 0.5
.absmask: .quad 0x7fffffffffffffff
          .quad 0x7fffffffffffffff
