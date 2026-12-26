.text
.globl ni_flattening
ni_flattening:
    xor %r8, %r8
    
.L_loop:
    cmp %rdi, %r8
    jge .L_done
    
    mov %r8, %r9
    imul $56, %r9
    
    movsd 32(%rsi,%r9), %xmm0
    movsd 88(%rsi,%r9), %xmm1
    movsd 144(%rsi,%r9), %xmm2
    movsd 200(%rsi,%r9), %xmm3
    movsd 256(%rsi,%r9), %xmm4
    
    movsd 120(%rsi,%r9), %xmm5
    movsd 176(%rsi,%r9), %xmm6
    movsd 152(%rsi,%r9), %xmm7
    
    movsd .L_const_one(%rip), %xmm14
    movsd .L_const_zero(%rip), %xmm15
    
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    andpd .L_sign_mask(%rip), %xmm8
    
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    andpd .L_sign_mask(%rip), %xmm9
    
    movsd .L_const_eta(%rip), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13
    
    movsd .L_const_085(%rip), %xmm12
    subsd %xmm11, %xmm12
    divsd .L_const_01(%rip), %xmm12
    minsd %xmm14, %xmm12
    maxsd %xmm15, %xmm12
    
    comisd %xmm5, %xmm6
    jae .L_else
    
    movsd .L_const_075(%rip), %xmm0
    subsd %xmm13, %xmm0
    divsd .L_const_05(%rip), %xmm0
    minsd %xmm14, %xmm0
    maxsd %xmm12, %xmm0
    jmp .L_store
    
.L_else:
    movsd %xmm14, %xmm0
    
.L_store:
    movsd %xmm0, (%rdx,%r8,8)
    inc %r8
    jmp .L_loop
    
.L_done:
    ret

.section .rodata
.L_sign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.L_const_one:
    .double 1.0
.L_const_zero:
    .double 0.0
.L_const_eta:
    .double 1e-99
.L_const_085:
    .double 0.85
.L_const_075:
    .double 0.75
.L_const_01:
    .double 0.1
.L_const_05:
    .double 0.5
