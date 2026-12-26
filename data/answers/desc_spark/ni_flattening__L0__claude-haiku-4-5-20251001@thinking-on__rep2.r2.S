.section .rodata
.align 8
const_1e99: .double 1e-99
const_085:  .double 0.85
const_010:  .double 0.10
const_075:  .double 0.75
const_050:  .double 0.50
const_100:  .double 1.0
const_000:  .double 0.0
mask_abs:   .quad 0x7FFFFFFFFFFFFFFF
            .quad 0x7FFFFFFFFFFFFFFF

.text
.globl ni_flattening
ni_flattening:
    test %rdi, %rdi
    jle .Lend
    
    xor %rcx, %rcx
    
.Lloop:
    cmp %rcx, %rdi
    jge .Lend
    
    mov %rcx, %rax
    imul $56, %rax
    
    ; Calculate dp = |Q(i+1, PRES) - Q(i-1, PRES)|
    movsd 88(%rsi,%rax), %xmm0
    movsd 200(%rsi,%rax), %xmm1
    subsd %xmm0, %xmm1
    andpd mask_abs(%rip), %xmm1
    movsd %xmm1, %xmm4           ; Save dp to xmm4
    
    ; Calculate dp2 = |Q(i+2, PRES) - Q(i-2, PRES)|
    movsd 32(%rsi,%rax), %xmm2
    movsd 256(%rsi,%rax), %xmm3
    subsd %xmm2, %xmm3
    andpd mask_abs(%rip), %xmm3
    
    ; Calculate b = dp / max(dp2, 1e-99)
    movsd const_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm3
    movsd %xmm4, %xmm0           ; Load dp back
    divsd %xmm3, %xmm0
    
    ; Calculate z = dp / (Q(i, GAMC) * Q(i, PRES))
    movsd 144(%rsi,%rax), %xmm1  ; Q(i, PRES)
    movsd 152(%rsi,%rax), %xmm2  ; Q(i, GAMC)
    mulsd %xmm1, %xmm2
    movsd %xmm4, %xmm3           ; Load dp back for z calculation
    divsd %xmm2, %xmm3
    
    ; Calculate a = (0.85 - b) / 0.10
    movsd const_085(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd const_010(%rip), %xmm2
    divsd %xmm2, %xmm1
    
    ; Clamp a to [0, 1]
    movsd const_100(%rip), %xmm2
    minsd %xmm2, %xmm1
    movsd const_000(%rip), %xmm4
    maxsd %xmm4, %xmm1
    
    movsd const_100(%rip), %xmm5
    
    ; Check if Q(i+1, VELX) < Q(i, VELX)
    movsd 120(%rsi,%rax), %xmm6
    movsd 176(%rsi,%rax), %xmm7
    
    comisd %xmm6, %xmm7
    jnb .Lendif
    
    ; Calculate fz = (0.75 - z) / 0.50
    movsd const_075(%rip), %xmm6
    subsd %xmm3, %xmm6
    movsd const_050(%rip), %xmm7
    divsd %xmm7, %xmm6
    
    ; Clamp fz to be at most 1.0
    movsd const_100(%rip), %xmm7
    minsd %xmm7, %xmm6
    
    ; f = max(a, fz)
    maxsd %xmm1, %xmm6
    movsd %xmm6, %xmm5
    
.Lendif:
    ; Clamp f to be at most 1.0
    movsd const_100(%rip), %xmm6
    minsd %xmm6, %xmm5
    movsd %xmm5, (%rdx,%rcx,8)
    
    inc %rcx
    jmp .Lloop
    
.Lend:
    ret
