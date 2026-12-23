.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # rdi = n
    # rsi = q (pointer to data)
    # rdx = flat (output array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    cmp $1, %rdi
    jl .Lreturn
    
    xor %r8, %r8        # i = 0
    
.Lloop:
    cmp %r8, %rdi
    jge .Lreturn
    
    # Helper: r9 = i + 2 for base offset
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9       # 7 * 8 bytes
    
    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    mov %r9, %r10
    add $56, %r10       # i+3
    movsd 32(%rsi, %r10, 1), %xmm0   # Q(i+1, PRES) at offset 4*8
    
    mov %r9, %r10
    sub $56, %r10       # i+1
    movsd 32(%rsi, %r10, 1), %xmm1   # Q(i-1, PRES)
    subsd %xmm1, %xmm0
    
    # |dp|
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    cmpsd $1, %xmm0, %xmm2
    movsd %xmm0, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    blendvpd %xmm2, %xmm4, %xmm3
    movsd %xmm3, %xmm0   # |dp|
    
    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    mov %r9, %r10
    add $112, %r10      # i+4
    movsd 32(%rsi, %r10, 1), %xmm1   # Q(i+2, PRES)
    
    mov %r9, %r10
    sub $112, %r10      # i
    movsd 32(%rsi, %r10, 1), %xmm2   # Q(i-2, PRES)
    subsd %xmm2, %xmm1
    
    # |dp2|
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    cmpsd $1, %xmm1, %xmm3
    movsd %xmm1, %xmm4
    xorpd %xmm5, %xmm5
    subsd %xmm4, %xmm5
    blendvpd %xmm3, %xmm5, %xmm4
    movsd %xmm4, %xmm1   # |dp2|
    
    # b = |dp| / max(|dp2|, 1e-99)
    movsd .LC_1em99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    divsd %xmm1, %xmm0   # b
    movsd %xmm0, %xmm9   # Save b
    
    # z = |dp| / (Q(i, GAMC) * Q(i, PRES))
    mov %r9, %r10
    movsd 32(%rsi, %r10, 1), %xmm1   # Q(i, PRES)
    
    mov %r9, %r10
    movsd 40(%rsi, %r10, 1), %xmm2   # Q(i, GAMC)
    mulsd %xmm1, %xmm2
    
    divsd %xmm2, %xmm0   # z = |dp| / (GAMC * PRES)
    movsd %xmm0, %xmm10  # Save z
    
    # a = (0.85 - b) / 0.10
    movsd .LC_085(%rip), %xmm0
    subsd %xmm9, %xmm0   # 0.85 - b
    movsd .LC_010(%rip), %xmm1
    divsd %xmm1, %xmm0   # a = (0.85 - b) / 0.10
    
    # a = min(a, 1.0); a = max(a, 0.0)
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm11  # Save a
    
    # f = 1.0
    movsd .LC_1(%rip), %xmm0
    
    # if (Q(i+1, VELX) < Q(i, VELX))
    mov %r9, %r10
    add $56, %r10
    movsd 8(%rsi, %r10, 1), %xmm1    # Q(i+1, VELX)
    
    mov %r9, %r10
    movsd 8(%rsi, %r10, 1), %xmm2    # Q(i, VELX)
    
    cmpsd $1, %xmm2, %xmm1  # xmm1 = -1 if Q(i+1, VELX) < Q(i, VELX)
    
    movsd %xmm1, %xmm3
    movmskpd %xmm3, %eax
    cmp $1, %eax
    jne .Lskip_if
    
    # fz = (0.75 - z) / 0.50
    movsd .LC_075(%rip), %xmm3
    subsd %xmm10, %xmm3  # 0.75 - z
    movsd .LC_050(%rip), %xmm4
    divsd %xmm4, %xmm3   # fz = (0.75 - z) / 0.50
    
    # fz = min(fz, 1.0)
    movsd .LC_1(%rip), %xmm4
    minsd %xmm4, %xmm3
    
    # f = max(a, fz)
    maxsd %xmm3, %xmm11
    movsd %xmm11, %xmm0
    
.Lskip_if:
    # flat[i] = min(f, 1.0)
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r8
    jmp .Lloop
    
.Lreturn:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC_1em99:  .double 1e-99
.LC_085:    .double 0.85
.LC_010:    .double 0.10
.LC_075:    .double 0.75
.LC_050:    .double 0.50
.LC_1:      .double 1.0
