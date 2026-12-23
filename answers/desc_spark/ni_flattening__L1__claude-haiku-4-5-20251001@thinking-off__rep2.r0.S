.section .rodata
.align 8
constant_085: .double 0.85
constant_010: .double 0.10
constant_075: .double 0.75
constant_050: .double 0.50
constant_1e99: .double 1e-99
constant_1: .double 1.0
constant_0: .double 0.0

.section .text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # rdx = flat (pointer to output)
    
    # We'll process cell by cell
    # For cell i (0 <= i < n):
    # q index for cell j: q + 7*(j+2)*8
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    
    xor %r15, %r15           # r15 = i (loop counter)
    
    # Load constants
    movsd constant_085(%rip), %xmm8
    movsd constant_010(%rip), %xmm9
    movsd constant_075(%rip), %xmm10
    movsd constant_050(%rip), %xmm11
    movsd constant_1e99(%rip), %xmm12
    movsd constant_1(%rip), %xmm13
    movsd constant_0(%rip), %xmm14
    
    jmp .loop_start
    
.loop:
    # Process cell i
    # Calculate indices:
    # p[i-2] at offset 7*(i+2-2)*8 = 7*i*8
    # p[i-1] at offset 7*(i+2-1)*8 = 7*(i+1)*8
    # p[i]   at offset 7*(i+2)*8
    # p[i+1] at offset 7*(i+3)*8
    # p[i+2] at offset 7*(i+4)*8
    
    mov %r15, %rax
    
    # Load p[i-2]
    mov %r15, %rcx
    sub $2, %rcx
    add $2, %rcx            # (i-2+2) = i
    imul $56, %rcx          # 7*8*i
    movsd (%r13, %rcx), %xmm0
    
    # Load p[i-1]
    mov %r15, %rcx
    sub $1, %rcx
    add $2, %rcx            # (i-1+2) = i+1
    imul $56, %rcx          # 7*8*(i+1)
    movsd (%r13, %rcx), %xmm1
    
    # Load p[i]
    mov %r15, %rcx
    add $2, %rcx            # i+2
    imul $56, %rcx          # 7*8*(i+2)
    movsd (%r13, %rcx), %xmm2
    
    # Load p[i+1]
    mov %r15, %rcx
    add $3, %rcx            # i+3
    imul $56, %rcx          # 7*8*(i+3)
    movsd (%r13, %rcx), %xmm3
    
    # Load p[i+2]
    mov %r15, %rcx
    add $4, %rcx            # i+4
    imul $56, %rcx          # 7*8*(i+4)
    movsd (%r13, %rcx), %xmm4
    
    # Load u[i]
    mov %r15, %rcx
    add $2, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm5   # offset 8 for x-velocity
    
    # Load u[i+1]
    mov %r15, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm6   # offset 8 for x-velocity
    
    # Load gamma[i]
    mov %r15, %rcx
    add $2, %rcx
    imul $56, %rcx
    movsd 40(%r13, %rcx), %xmm7  # offset 40 for gamma
    
    # Calculate d1 = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm15
    subsd %xmm1, %xmm15
    andpd .abs_mask(%rip), %xmm15  # absolute value
    
    # Calculate d2 = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm0
    subsd %xmm0, %xmm0
    movsd %xmm4, %xmm0
    subsd %xmm0, %xmm0
    # Recalculate d2
    movsd %xmm4, %xmm0
    movsd (%r13, %rcx), %xmm0  # reload p[i-2]
    mov %r15, %rcx
    sub $2, %rcx
    add $2, %rcx
    imul $56, %rcx
    movsd (%r13, %rcx), %xmm0
    
    movsd %xmm4, %xmm3
    movsd (%r13, %rcx), %xmm0  # p[i-2]
    subsd %xmm0, %xmm3
    
    # Let me restart with cleaner register management
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    mov %rdi, -8(%rbp)       # n
    mov %rsi, -16(%rbp)      # q
    mov %rdx, -24(%rbp)      # flat
    xor %rax, %rax           # i = 0
    
.cell_loop:
    cmp -8(%rbp), %rax
    jge .done
    
    mov -16(%rbp), %rsi      # q
    mov -24(%rbp), %rdx      # flat
    
    # Calculate offsets for cells i-2, i-1, i, i+1, i+2
    mov %rax, %rcx
    add $2, %rcx
    imul $56, %rcx           # cell i offset in bytes (7*8)
    
    movsd -112(%rsi, %rcx), %xmm0  # p[i-2]
    movsd -56(%rsi, %rcx), %xmm1   # p[i-1]
    movsd (%rsi, %rcx), %xmm2      # p[i]
    movsd 56(%rsi, %rcx), %xmm3    # p[i+1]
    movsd 112(%rsi, %rcx), %xmm4   # p[i+2]
    
    movsd 8(%rsi, %rcx), %xmm5     # u[i]
    movsd 64(%rsi, %rcx), %xmm6    # u[i+1]
    movsd 40(%rsi, %rcx), %xmm7    # gamma[i]
    
    # d1 = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    
    # Get absolute value of d1
    movsd .abs_mask(%rip), %xmm9
    andpd %xmm9, %xmm8
    
    # d2 = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm10
    subsd %xmm0, %xmm10
    andpd %xmm9, %xmm10
    
    # b = d1 / max(d2, 1e-99)
    movsd .const_1e99(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11     # b in xmm11
    
    # z = d1 / (gamma[i] * p[i])
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13     # z in xmm13
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .const_085(%rip), %xmm14
    subsd %xmm11, %xmm14
    divsd .const_010(%rip), %xmm14
    
    movsd .const_1(%rip), %xmm9
    minsd %xmm9, %xmm14
    maxsd .const_0(%rip), %xmm14   # a in xmm14
    
    # f = 1
    movsd .const_1(%rip), %xmm15
    
    # if u[i+1] < u[i]: f = max(a, min(1, (0.75 - z) / 0.50))
    comisd %xmm5, %xmm6
    jnl .skip_update
    
    movsd .const_075(%rip), %xmm12
    subsd %xmm13, %xmm12
    divsd .const_050(%rip), %xmm12
    minsd %xmm9, %xmm12
    maxsd %xmm14, %xmm12     # max(a, min(1, (0.75-z)/0.50))
    mov %xmm12, %xmm15
    
.skip_update:
    # flat[i] = min(1, f)
    minsd %xmm9, %xmm15
    
    movsd %xmm15, (%rdx, %rax, 8)
    
    inc %rax
    jmp .cell_loop
    
.done:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.const_085: .double 0.85
.const_010: .double 0.10
.const_075: .double 0.75
.const_050: .double 0.50
.const_1e99: .double 1e-99
.const_1: .double 1.0
.const_0: .double 0.0
.abs_mask: .quad 0x7fffffffffffffff
