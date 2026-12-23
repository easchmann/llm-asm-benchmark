.globl spark_flattening

spark_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (const double *, primitive state array)
    # rdx = flat (double *, output array)
    
    xor %rax, %rax  # i = 0
    
.loop_i:
    cmp %rax, %rdi
    jge .done
    
    # Initialize m = 1.0
    movsd .LC_one(%rip), %xmm0
    
    # Start inner loop with j = i - 1
    lea -1(%rax), %rcx
    
    # Loop over 3 values of j: i-1, i, i+1
    mov $3, %r8
    
.loop_j:
    # Compute 7*j for indexing
    # Cell j stores: density, u, v, w, p, gamma, energy
    # at indices: 7j+21, 7j+22, ..., 7j+27
    mov %rcx, %r9
    imul $7, %r9
    
    # Load pressures for cells j-1, j, j+1, j-2, j+2
    # Pressure is at offset +4 from cell base = 7i+25
    # So p[j-1] at 7j+18, p[j] at 7j+25, etc.
    movsd 144(%rsi, %r9, 8), %xmm1   # p[j-1]  (7j+18)*8
    movsd 200(%rsi, %r9, 8), %xmm2   # p[j]    (7j+25)*8
    movsd 256(%rsi, %r9, 8), %xmm3   # p[j+1]  (7j+32)*8
    movsd 88(%rsi, %r9, 8), %xmm4    # p[j-2]  (7j+11)*8
    movsd 312(%rsi, %r9, 8), %xmm5   # p[j+2]  (7j+39)*8
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm6
    subsd %xmm1, %xmm6
    andpd .LC_abs_mask(%rip), %xmm6
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm5, %xmm7
    subsd %xmm4, %xmm7
    andpd .LC_abs_mask(%rip), %xmm7
    
    # beta = d1 / max(d2, 1e-99)
    movsd .LC_eps(%rip), %xmm9
    maxsd %xmm7, %xmm9
    movsd %xmm6, %xmm8
    divsd %xmm9, %xmm8
    
    # Load gamma[j] at index 7j+26
    movsd 208(%rsi, %r9, 8), %xmm9
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm9, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm6, %xmm11
    divsd %xmm10, %xmm11
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .LC_085(%rip), %xmm10
    subsd %xmm8, %xmm10
    movsd .LC_01(%rip), %xmm13
    divsd %xmm13, %xmm10
    movsd .LC_zero(%rip), %xmm13
    maxsd %xmm13, %xmm10
    movsd .LC_one(%rip), %xmm13
    minsd %xmm13, %xmm10
    
    # Load velocities: u[j-1] at 7j+15, u[j+1] at 7j+29
    # u is x-velocity at offset +1 from cell base
    movsd 120(%rsi, %r9, 8), %xmm12  # u[j-1]
    movsd 232(%rsi, %r9, 8), %xmm13  # u[j+1]
    
    # Check if u[j+1] < u[j-1]
    comisd %xmm12, %xmm13
    jge .else_case
    
    # If u[j+1] < u[j-1]:
    # f = max(f, min(1, (0.75 - z) / 0.5))
    movsd .LC_075(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd .LC_05(%rip), %xmm13
    divsd %xmm13, %xmm12
    movsd .LC_zero(%rip), %xmm13
    maxsd %xmm13, %xmm12
    movsd .LC_one(%rip), %xmm13
    minsd %xmm13, %xmm12
    maxsd %xmm10, %xmm12
    movsd %xmm12, %xmm10
    
    jmp .endif_case
    
.else_case:
    # If u[j+1] >= u[j-1]: f = 1
    movsd .LC_one(%rip), %xmm10
    
.endif_case:
    
    # m = min(m, f)
    minsd %xmm10, %xmm0
    
    # Next j value
    add $1, %rcx
    dec %r8
    jnz .loop_j
    
    # flat[i] = m
    movsd %xmm0, (%rdx, %rax, 8)
    
    # Next i value
    add $1, %rax
    jmp .loop_i
    
.done:
    ret

.section .rodata
.LC_one:        .double 1.0
.LC_zero:       .double 0.0
.LC_eps:        .double 1e-99
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_01:         .double 0.1
.LC_05:         .double 0.5
.LC_abs_mask:   .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
