.globl ni_flattening
.p2align 4
ni_flattening:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # rdx = flat (output array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    test %rdi, %rdi
    jle .ni_done
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = q
    mov %rdx, %r14        # r14 = flat
    xor %r15, %r15        # r15 = i (loop counter)
    
    # Load constants
    movsd .LC_1e99(%rip), %xmm15
    movsd .LC_085(%rip), %xmm14
    movsd .LC_010(%rip), %xmm13
    movsd .LC_075(%rip), %xmm12
    movsd .LC_050(%rip), %xmm11
    movsd .LC_1(%rip), %xmm10
    movsd .LC_0(%rip), %xmm9
    
.ni_loop:
    cmp %r15, %r12
    jle .ni_done
    
    # For cell i, we need cells i-2, i-1, i, i+1, i+2
    # Cell indices in q: -2, -1, 0, ..., n+1
    # Actual indices: i-2 to n+1, so we offset by 2
    # q index for cell i = 7*(i+2) for the first element
    # Pressure is at offset 4 (0-indexed) within cell
    
    mov %r15, %rax
    add $2, %rax           # Adjusted index i+2
    lea (%r13,%rax,8), %rbx  # rbx = &q[0] + 8*(i+2)
    
    # Load pressures (offset 4 within cell means 32 bytes into cell data)
    movsd 32(%rbx,-112), %xmm0       # p[i-2]: 7*(i+2-4)*8 = (i-2)*56
    movsd 32(%rbx,-56), %xmm1        # p[i-1]: 7*(i+2-3)*8 = (i-1)*56
    movsd 32(%rbx), %xmm2            # p[i]: 7*(i+2)*8
    movsd 32(%rbx,56), %xmm3         # p[i+1]: 7*(i+3)*8
    movsd 32(%rbx,112), %xmm4        # p[i+2]: 7*(i+4)*8
    
    # Load velocities (offset 1, so 8 bytes)
    movsd 8(%rbx,-56), %xmm5         # u[i-1]
    movsd 8(%rbx), %xmm6             # u[i]
    movsd 8(%rbx,56), %xmm7          # u[i+1]
    
    # Load gamma (offset 5, so 40 bytes)
    movsd 40(%rbx), %xmm8            # gamma[i]
    
    # d1 = |p[i+1] - p[i-1]|
    subsd %xmm1, %xmm3
    andpd .LC_ABS_MASK(%rip), %xmm3
    movsd %xmm3, %xmm5               # d1 in xmm5
    
    # d2 = |p[i+2] - p[i-2]|
    subsd %xmm0, %xmm4
    andpd .LC_ABS_MASK(%rip), %xmm4  # d2 in xmm4
    
    # b = d1 / max(d2, 1e-99)
    maxsd %xmm15, %xmm4
    movsd %xmm5, %xmm3
    divsd %xmm4, %xmm3               # b in xmm3
    
    # z = d1 / (gamma[i] * p[i])
    mulsd %xmm2, %xmm8
    movsd %xmm5, %xmm4
    divsd %xmm8, %xmm4               # z in xmm4
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd %xmm14, %xmm0
    subsd %xmm3, %xmm0               # 0.85 - b
    divsd %xmm13, %xmm0              # / 0.10
    minsd %xmm10, %xmm0
    maxsd %xmm9, %xmm0               # a in xmm0
    
    # f = 1.0
    movsd %xmm10, %xmm1
    
    # Check if u[i+1] < u[i]
    comisd %xmm6, %xmm7
    jae .ni_store
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd %xmm12, %xmm2
    subsd %xmm4, %xmm2               # 0.75 - z
    divsd %xmm11, %xmm2              # / 0.50
    minsd %xmm10, %xmm2
    maxsd %xmm0, %xmm2               # max(a, ...)
    movsd %xmm2, %xmm1
    
.ni_store:
    # flat[i] = min(1, f)
    minsd %xmm10, %xmm1
    movsd %xmm1, (%r14,%r15,8)
    
    inc %r15
    jmp .ni_loop
    
.ni_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_0:        .double 0.0
.LC_1:        .double 1.0
.LC_010:      .double 0.10
.LC_050:      .double 0.50
.LC_075:      .double 0.75
.LC_085:      .double 0.85
.LC_1e99:     .double 1e-99
.LC_ABS_MASK: .quad 0x7fffffffffffffff
              .quad 0x0
