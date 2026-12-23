.globl ni_flattening

ni_flattening:
    pushq %rbp
    movq %rsp, %rbp
    
    test %rdi, %rdi
    jle .done
    
    xorq %rcx, %rcx
    
.loop_i:
    cmpq %rdi, %rcx
    jge .done
    
    movq %rcx, %rax
    imulq $56, %rax
    
    movsd 88(%rsi,%rax,1), %xmm1
    movsd 200(%rsi,%rax,1), %xmm2
    
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm5
    andpd abs_mask(%rip), %xmm5
    
    movsd 32(%rsi,%rax,1), %xmm3
    movsd 256(%rsi,%rax,1), %xmm4
    
    subsd %xmm3, %xmm4
    andpd abs_mask(%rip), %xmm4
    
    movsd eta_const(%rip), %xmm0
    maxsd %xmm0, %xmm4
    
    movsd %xmm5, %xmm6
    divsd %xmm4, %xmm6
    
    movsd 144(%rsi,%rax,1), %xmm7
    movsd 152(%rsi,%rax,1), %xmm8
    
    mulsd %xmm7, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    
    movsd const_085(%rip), %xmm10
    subsd %xmm6, %xmm10
    divsd const_01(%rip), %xmm10
    minsd const_1(%rip), %xmm10
    maxsd const_0(%rip), %xmm10
    
    movsd 120(%rsi,%rax,1), %xmm1
    movsd 176(%rsi,%rax,1), %xmm2
    
    comisd %xmm1, %xmm2
    jae .set_f_to_1
    
    movsd const_075(%rip), %xmm11
    subsd %xmm9, %xmm11
    divsd const_05(%rip), %xmm11
    minsd const_1(%rip), %xmm11
    maxsd %xmm10, %xmm11
    
    movsd %xmm11, (%rdx,%rcx,8)
    jmp .next_i
    
.set_f_to_1:
    movsd const_1(%rip), %xmm11
    movsd %xmm11, (%rdx,%rcx,8)
    
.next_i:
    incq %rcx
    jmp .loop_i
    
.done:
    popq %rbp
    ret

.section .rodata
.align 8
eta_const:      .double 1e-99
const_085:      .double 0.85
const_075:      .double 0.75
const_01:       .double 0.1
const_05:       .double 0.5
const_1:        .double 1.0
const_0:        .double 0.0

.align 16
abs_mask:       .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
