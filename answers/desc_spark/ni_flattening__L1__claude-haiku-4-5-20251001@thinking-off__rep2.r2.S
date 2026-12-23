.section .rodata
.align 8
const_085: .double 0.85
const_010: .double 0.10
const_075: .double 0.75
const_050: .double 0.50
const_1e99: .double 1e-99
const_1: .double 1.0
const_0: .double 0.0
abs_mask: .quad 0x7fffffffffffffff

.section .text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # rdx = flat (pointer to output)
    
    push %rbp
    mov %rsp, %rbp
    
    # n in rdi, q in rsi, flat in rdx
    # Loop counter in rax
    xor %rax, %rax
    
.cell_loop:
    cmp %rdi, %rax
    jge .done
    
    # Calculate byte offset for cell i (offset = 7*8*(i+2))
    mov %rax, %rcx
    add $2, %rcx
    imul $56, %rcx           # 7*8 = 56 bytes per cell
    
    # Load pressure values: p[i-2], p[i-1], p[i], p[i+1], p[i+2]
    # Pressure is at offset 32 within each cell
    movsd -80(%rsi, %rcx), %xmm0   # p[i-2] = offset - 112 + 32 = -80
    movsd -24(%rsi, %rcx), %xmm1   # p[i-1] = offset - 56 + 32 = -24
    movsd 32(%rsi, %rcx), %xmm2    # p[i] = offset + 32
    movsd 88(%rsi, %rcx), %xmm3    # p[i+1] = offset + 56 + 32 = 88
    movsd 144(%rsi, %rcx), %xmm4   # p[i+2] = offset + 112 + 32 = 144
    
    # Load velocity u[i] and u[i+1] (offset 8 for x-velocity)
    movsd 8(%rsi, %rcx), %xmm5     # u[i]
    movsd 64(%rsi, %rcx), %xmm6    # u[i+1] = offset + 56 + 8 = 64
    
    # Load gamma[i] (offset 40 for adiabatic index)
    movsd 40(%rsi, %rcx), %xmm7    # gamma[i]
    
    # d1 = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    andpd abs_mask(%rip), %xmm8    # absolute value
    
    # d2 = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    andpd abs_mask(%rip), %xmm9    # absolute value
    
    # b = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11            # b in xmm11
    
    # z = d1 / (gamma[i] * p[i])
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13           # z in xmm13
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_085(%rip), %xmm14
    subsd %xmm11, %xmm14
    divsd const_010(%rip), %xmm14
    
    movsd const_1(%rip), %xmm9
    minsd %xmm9, %xmm14
    movsd const_0(%rip), %xmm10
    maxsd %xmm10, %xmm14           # a in xmm14
    
    # f = 1.0
    movsd const_1(%rip), %xmm15
    
    # Check if u[i+1] < u[i]
    comisd %xmm5, %xmm6
    jnl .skip_update
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd const_075(%rip), %xmm12
    subsd %xmm13, %xmm12
    divsd const_050(%rip), %xmm12
    minsd %xmm9, %xmm12
    maxsd %xmm14, %xmm12
    movsd %xmm12, %xmm15
    
.skip_update:
    # flat[i] = min(1, f)
    minsd %xmm9, %xmm15
    
    movsd %xmm15, (%rdx, %rax, 8)
    
    inc %rax
    jmp .cell_loop
    
.done:
    pop %rbp
    ret
