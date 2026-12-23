.section .rodata
.align 8
const_000: .double 0.0
const_010: .double 0.10
const_050: .double 0.50
const_075: .double 0.75
const_085: .double 0.85
const_100: .double 1.0
const_1e99: .double 1e-99

.section .text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    test %rdi, %rdi
    jle .done
    
    xor %rcx, %rcx
    
.loop:
    cmp %rcx, %rdi
    jle .done
    
    mov %rcx, %rax
    imul $7, %rax
    
    movsd 32(%rsi, %rax, 8), %xmm0
    movsd 88(%rsi, %rax, 8), %xmm1
    movsd 144(%rsi, %rax, 8), %xmm2
    movsd 200(%rsi, %rax, 8), %xmm3
    movsd 256(%rsi, %rax, 8), %xmm4
    
    movsd 120(%rsi, %rax, 8), %xmm5
    movsd 176(%rsi, %rax, 8), %xmm6
    
    movsd 152(%rsi, %rax, 8), %xmm7
    
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    movsd %xmm8, %xmm14
    xorpd %xmm15, %xmm15
    subsd %xmm8, %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, %xmm8
    
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    movsd %xmm9, %xmm14
    xorpd %xmm15, %xmm15
    subsd %xmm9, %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, %xmm9
    
    movsd const_1e99(%rip), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13
    
    movsd const_085(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd const_010(%rip), %xmm10
    divsd %xmm10, %xmm12
    movsd const_100(%rip), %xmm10
    minsd %xmm10, %xmm12
    movsd const_000(%rip), %xmm10
    maxsd %xmm10, %xmm12
    
    movsd const_100(%rip), %xmm14
    
    comisd %xmm5, %xmm6
    jnc .skip_update
    
    movsd const_075(%rip), %xmm15
    subsd %xmm13, %xmm15
    movsd const_050(%rip), %xmm10
    divsd %xmm10, %xmm15
    movsd const_100(%rip), %xmm10
    minsd %xmm10, %xmm15
    maxsd %xmm12, %xmm15
    movsd %xmm15, %xmm14
    
.skip_update:
    movsd const_100(%rip), %xmm15
    minsd %xmm15, %xmm14
    
    movsd %xmm14, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp .loop
    
.done:
    ret
