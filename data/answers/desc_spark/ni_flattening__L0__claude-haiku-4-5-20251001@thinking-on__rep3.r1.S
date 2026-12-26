.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    cmp $0, %rdi
    jle .Lend
    
    xor %r8, %r8
    sub $32, %rsp
    
.Lloop:
    cmp %r8, %rdi
    jge .Lend
    
    # r9 = q + 56*i (base offset for cell i)
    mov %r8, %r9
    imul $56, %r9
    add %rsi, %r9
    
    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    movsd 200(%r9), %xmm0
    subsd 88(%r9), %xmm0
    movsd %xmm0, 0(%rsp)
    
    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd 256(%r9), %xmm1
    subsd 32(%r9), %xmm1
    movsd %xmm1, 8(%rsp)
    
    # |dp| and |dp2|
    movsd .Lmask(%rip), %xmm3
    movsd 0(%rsp), %xmm0
    andpd %xmm3, %xmm0
    movsd %xmm0, 0(%rsp)
    
    movsd 8(%rsp), %xmm1
    andpd %xmm3, %xmm1
    movsd %xmm1, 8(%rsp)
    
    # b = |dp| / max(|dp2|, 1e-99)
    movsd .Lconst_1e_99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd 0(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsp)
    
    # z = |dp| / (Q(i,GAMC) * Q(i,PRES))
    movsd 152(%r9), %xmm0
    mulsd 144(%r9), %xmm0
    movsd 0(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)
    
    # a = (0.85 - b) / 0.10
    movsd .Lconst_0_85(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lconst_0_10(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # a = clamp(a, 0.0, 1.0)
    movsd .Lconst_0_0(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd .Lconst_1_0(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 20(%rsp)
    
    # f = 1.0
    movsd .Lconst_1_0(%rip), %xmm0
    
    # evaluate Q(i+1,VELX) < Q(i,VELX)
    movsd 176(%r9), %xmm1
    comisd 120(%r9), %xmm1
    jae .Lskip_if
    
    # fz = (0.75 - z) / 0.50
    movsd .Lconst_0_75(%rip), %xmm1
    movsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd .Lconst_0_50(%rip), %xmm2
    divsd %xmm2, %xmm1
    
    # fz = min(fz, 1.0)
    movsd .Lconst_1_0(%rip), %xmm2
    minsd %xmm2, %xmm1
    
    # f = max(a, fz)
    movsd 20(%rsp), %xmm0
    maxsd %xmm1, %xmm0
    
.Lskip_if:
    # flat[i] = min(f, 1.0)
    movsd .Lconst_1_0(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%r8,8)
    
    inc %r8
    jmp .Lloop
    
.Lend:
    add $32, %rsp
    ret

.section .rodata
.p2align 3
.Lmask:        .quad 0x7FFFFFFFFFFFFFFF
.Lconst_1e_99: .double 1e-99
.Lconst_0_85:  .double 0.85
.Lconst_0_10:  .double 0.10
.Lconst_0_75:  .double 0.75
.Lconst_0_50:  .double 0.50
.Lconst_1_0:   .double 1.0
.Lconst_0_0:   .double 0.0
