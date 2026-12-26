.section .rodata
.align 8
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF
const_1e99: .double 1e-99
const_085:  .double 0.85
const_010:  .double 0.10
const_075:  .double 0.75
const_050:  .double 0.50
const_100:  .double 1.0
const_000:  .double 0.0

.text
.globl ni_flattening
ni_flattening:
    cmp $0, %rdi
    jle .Lend
    
    # Load constants into XMM registers
    lea abs_mask(%rip), %r8
    movsd (%r8), %xmm14
    
    lea const_1e99(%rip), %r8
    movsd (%r8), %xmm13
    
    lea const_085(%rip), %r8
    movsd (%r8), %xmm12
    
    lea const_010(%rip), %r8
    movsd (%r8), %xmm11
    
    lea const_075(%rip), %r8
    movsd (%r8), %xmm10
    
    lea const_050(%rip), %r8
    movsd (%r8), %xmm9
    
    lea const_100(%rip), %r8
    movsd (%r8), %xmm8
    
    lea const_000(%rip), %r8
    movsd (%r8), %xmm7
    
    xor %rcx, %rcx
    
.Lloop:
    cmp %rcx, %rdi
    jge .Lend
    
    # Calculate dp = |Q(i+1, PRES) - Q(i-1, PRES)|
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd 32(%rsi,%rax), %xmm0
    movsd 144(%rsi,%rax), %xmm1
    
    subsd %xmm0, %xmm1
    andpd %xmm14, %xmm1
    movsd %xmm1, %xmm4
    
    # Calculate dp2 = |Q(i+2, PRES) - Q(i-2, PRES)|
    mov %rcx, %rax
    imul $56, %rax
    
    movsd 32(%rsi,%rax), %xmm0
    movsd 256(%rsi,%rax), %xmm2
    
    subsd %xmm0, %xmm2
    andpd %xmm14, %xmm2
    
    # b = dp / max(dp2, 1e-99)
    maxsd %xmm13, %xmm2
    movsd %xmm4, %xmm1
    divsd %xmm2, %xmm1
    
    # Load Q(i, PRES), Q(i, GAMC), Q(i, VELX)
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    
    movsd 32(%rsi,%rax), %xmm0
    movsd 40(%rsi,%rax), %xmm3
    movsd 8(%rsi,%rax), %xmm5
    
    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    mulsd %xmm0, %xmm3
    movsd %xmm4, %xmm2
    divsd %xmm3, %xmm2
    movsd %xmm2, %xmm6
    
    # a = (0.85 - b) / 0.10
    movsd %xmm12, %xmm0
    subsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    
    # Clamp a to [0, 1]
    minsd %xmm8, %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, %xmm3
    
    # f = 1.0
    movsd %xmm8, %xmm1
    
    # Load Q(i+1, VELX)
    movsd 64(%rsi,%rax), %xmm0
    
    # if (Q(i+1, VELX) < Q(i, VELX))
    comisd %xmm5, %xmm0
    jb .Lthen
    jmp .Lendif
    
.Lthen:
    # fz = (0.75 - z) / 0.50
    movsd %xmm10, %xmm0
    subsd %xmm6, %xmm0
    divsd %xmm9, %xmm0
    
    # Clamp fz to [0, 1]
    minsd %xmm8, %xmm0
    
    # f = max(a, fz)
    maxsd %xmm0, %xmm3
    movsd %xmm3, %xmm1
    
.Lendif:
    # flat[i] = min(f, 1.0)
    minsd %xmm8, %xmm1
    
    # Store flat[i]
    movsd %xmm1, (%rdx,%rcx,8)
    
    # Next iteration
    inc %rcx
    jmp .Lloop
    
.Lend:
    ret
