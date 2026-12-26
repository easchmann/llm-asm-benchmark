.section .rodata
.align 8
const_000: .double 0.0
const_050: .double 0.50
const_010: .double 0.10
const_075: .double 0.75
const_085: .double 0.85
const_1e99: .double 1e-99
const_100: .double 1.0

.align 16
abs_mask_d: .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff

.section .text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # rdi = n (number of cells)
    # rsi = q (pointer to q array)
    # rdx = flat (pointer to flat array)
    
    test %rdi, %rdi
    jle .done
    
    xor %rcx, %rcx          # i = 0
    
.loop:
    cmp %rcx, %rdi
    jle .done
    
    # Calculate base offset: 7*i (in doubles)
    mov %rcx, %rax
    imul $7, %rax
    
    # Load pressures
    movsd 32(%rsi, %rax, 8), %xmm0   # p[i-2] at index 7*i + 4
    movsd 88(%rsi, %rax, 8), %xmm1   # p[i-1] at index 7*i + 11
    movsd 144(%rsi, %rax, 8), %xmm2  # p[i] at index 7*i + 18
    movsd 200(%rsi, %rax, 8), %xmm3  # p[i+1] at index 7*i + 25
    movsd 256(%rsi, %rax, 8), %xmm4  # p[i+2] at index 7*i + 32
    
    # Load velocities
    movsd 120(%rsi, %rax, 8), %xmm5  # u[i] at index 7*i + 15
    movsd 176(%rsi, %rax, 8), %xmm6  # u[i+1] at index 7*i + 22
    
    # Load gamma
    movsd 152(%rsi, %rax, 8), %xmm7  # gamma[i] at index 7*i + 19
    
    # d1 = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    movapd abs_mask_d(%rip), %xmm14
    andpd %xmm14, %xmm8
    
    # d2 = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    andpd %xmm14, %xmm9
    
    # b = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    
    # z = d1 / (gamma[i] * p[i])
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_085(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd const_010(%rip), %xmm10
    divsd %xmm10, %xmm12
    movsd const_100(%rip), %xmm10
    minsd %xmm10, %xmm12
    movsd const_000(%rip), %xmm10
    maxsd %xmm10, %xmm12
    
    # f = 1.0
    movsd const_100(%rip), %xmm14
    
    # if u[i+1] < u[i]:
    comisd %xmm5, %xmm6
    jnc .skip_update
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd const_075(%rip), %xmm15
    subsd %xmm13, %xmm15
    movsd const_050(%rip), %xmm10
    divsd %xmm10, %xmm15
    movsd const_100(%rip), %xmm10
    minsd %xmm10, %xmm15
    maxsd %xmm12, %xmm15
    movsd %xmm15, %xmm14
    
.skip_update:
    # flat[i] = min(1, f)
    movsd const_100(%rip), %xmm15
    minsd %xmm15, %xmm14
    
    # Store result
    movsd %xmm14, (%rdx, %rcx, 8)
    
    # Loop
    inc %rcx
    jmp .loop
    
.done:
    ret
