.section .rodata
.align 8
.LC0: .double 1e-99
.LC1: .double 1.0
.LC2: .double 0.85
.LC3: .double 0.10
.LC4: .double 0.75
.LC5: .double 0.50

.align 16
.abs_mask: 
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    cmp $0, %rdi
    jle .Lend
    
    xor %rcx, %rcx          # i = 0
    
.Lloop:
    cmp %rcx, %rdi
    jle .Lend
    
    mov %rcx, %rax
    imul $56, %rax          # rax = 56*i (byte offset in q)
    
    # Load values: p[i-2], p[i-1], p[i], p[i+1], p[i+2]
    movsd 32(%rsi,%rax), %xmm0    # p[i-2]
    movsd 88(%rsi,%rax), %xmm1    # p[i-1]
    movsd 144(%rsi,%rax), %xmm2   # p[i]
    movsd 200(%rsi,%rax), %xmm3   # p[i+1]
    movsd 256(%rsi,%rax), %xmm4   # p[i+2]
    
    # Load velocities and gamma
    movsd 120(%rsi,%rax), %xmm5   # u[i]
    movsd 176(%rsi,%rax), %xmm6   # u[i+1]
    movsd 152(%rsi,%rax), %xmm7   # gamma[i]
    
    # d1 = |p[i+1] - p[i-1]|
    subsd %xmm1, %xmm3
    andpd .abs_mask(%rip), %xmm3
    
    # d2 = |p[i+2] - p[i-2]|
    subsd %xmm0, %xmm4
    andpd .abs_mask(%rip), %xmm4
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC0(%rip), %xmm11
    maxsd %xmm11, %xmm4
    movsd %xmm3, %xmm8
    divsd %xmm4, %xmm8
    
    # z = d1 / (gamma[i] * p[i])
    mulsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    divsd %xmm7, %xmm9
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC2(%rip), %xmm10
    subsd %xmm8, %xmm10
    divsd .LC3(%rip), %xmm10
    movsd .LC1(%rip), %xmm11
    minsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    
    # f = 1
    movsd .LC1(%rip), %xmm11
    
    # Check if u[i+1] < u[i]
    ucomisd %xmm5, %xmm6
    jae .Lno_update
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC4(%rip), %xmm12
    subsd %xmm9, %xmm12
    divsd .LC5(%rip), %xmm12
    movsd .LC1(%rip), %xmm13
    minsd %xmm13, %xmm12
    maxsd %xmm10, %xmm12
    movsd %xmm12, %xmm11
    
.Lno_update:
    # flat[i] = min(1, f)
    movsd .LC1(%rip), %xmm12
    minsd %xmm12, %xmm11
    movsd %xmm11, (%rdx,%rcx,8)
    
    inc %rcx
    jmp .Lloop
    
.Lend:
    ret
