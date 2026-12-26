.globl spark_flattening
.p2align 4
spark_flattening:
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
    
    cmp $1, %r12
    jl .L_return
    
    # Constants in xmm registers
    movsd .L_const_085(%rip), %xmm4      # 0.85
    movsd .L_const_075(%rip), %xmm5      # 0.75
    movsd .L_const_025(%rip), %xmm6      # 0.25
    movsd .L_const_001(%rip), %xmm7      # 0.01
    movsd .L_const_1e_99(%rip), %xmm8    # 1e-99
    movsd .L_const_0(%rip), %xmm9        # 0.0
    movsd .L_const_1(%rip), %xmm10       # 1.0
    
    xor %r15, %r15           # r15 = i (loop counter)
    
.L_loop_i:
    cmp %r15, %r12
    jle .L_return
    
    # Initialize min_val to 1.0
    movsd %xmm10, %xmm0      # min_val = 1.0
    
    # Process j = i-1, i, i+1
    mov %r15, %rbx           # rbx = j_offset
    sub $1, %rbx             # start at i-1
    
    xor %rcx, %rcx           # rcx = j loop counter (0, 1, 2)
    
.L_loop_j:
    cmp $3, %rcx
    jge .L_j_done
    
    # j = i - 1 + rcx
    mov %r15, %rax
    sub $1, %rax
    add %rcx, %rax           # rax = j
    
    # Get cells j-1, j, j+1, j+2, j-2
    # Cell index k: address = q + 7*8*(k+3) = q + 56*(k+3)
    
    # Pressure of cell j-1
    mov %rax, %rbx
    sub $1, %rbx             # j-1
    add $3, %rbx             # (j-1)+3
    mov $56, %rdx
    imul %rbx, %rdx
    movsd (%r13,%rdx), %xmm11    # density of j-1
    movsd 32(%r13,%rdx), %xmm12  # pressure of j-1 (offset 4*8)
    
    # Pressure of cell j+1
    mov %rax, %rbx
    add $1, %rbx             # j+1
    add $3, %rbx
    mov $56, %rdx
    imul %rbx, %rdx
    movsd (%r13,%rdx), %xmm11
    movsd 32(%r13,%rdx), %xmm13  # pressure of j+1
    
    # Pressure of cell j
    mov %rax, %rbx
    add $3, %rbx
    mov $56, %rdx
    imul %rbx, %rdx
    movsd 32(%r13,%rdx), %xmm11  # pressure of j
    movsd 40(%r13,%rdx), %xmm14  # gamma of j (offset 5*8)
    
    # Pressure of cell j-2
    mov %rax, %rbx
    sub $2, %rbx
    add $3, %rbx
    mov $56, %rdx
    imul %rbx, %rdx
    movsd 32(%r13,%rdx), %xmm15  # pressure of j-2
    
    # Pressure of cell j+2
    mov %rax, %rbx
    add $2, %rbx
    add $3, %rbx
    mov $56, %rdx
    imul %rbx, %rdx
    movsd 32(%r13,%rdx), %xmm2   # pressure of j+2
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm13, %xmm1
    subsd %xmm12, %xmm1
    andpd .L_abs_mask(%rip), %xmm1   # abs
    
    # denominator for beta = |p[j+2] - p[j-2]|
    movsd %xmm2, %xmm3
    subsd %xmm15, %xmm3
    andpd .L_abs_mask(%rip), %xmm3
    
    # beta = d / max(denominator, 1e-99)
    maxsd %xmm8, %xmm3
    movsd %xmm1, %xmm11
    divsd %xmm3, %xmm11     # beta
    
    # z = d / (gamma * pressure[j])
    movsd %xmm14, %xmm15
    mulsd %xmm11, %xmm15    # gamma * p[j]
    movsd %xmm1, %xmm2
    divsd %xmm15, %xmm2     # z
    
    # x-velocity of j-1
    mov %rax, %rbx
    sub $1, %rbx
    add $3, %rbx
    mov $56, %rdx
    imul %rbx, %rdx
    movsd 8(%r13,%rdx), %xmm3   # vx of j-1
    
    # x-velocity of j+1
    mov %rax, %rbx
    add $1, %rbx
    add $3, %rbx
    mov $56, %rdx
    imul %rbx, %rdx
    movsd 8(%r13,%rdx), %xmm15  # vx of j+1
    
    # Check if vx[j+1] < vx[j-1]
    movsd %xmm15, %xmm1
    cmpsd $1, %xmm3, %xmm1  # vx[j+1] < vx[j-1]? (returns all 1s or 0s)
    
    # Compute first term: (0.85 - beta) / 0.1 clamped to [0,1]
    movsd %xmm4, %xmm2
    subsd %xmm11, %xmm2     # 0.85 - beta
    movsd %xmm7, %xmm3
    divsd %xmm3, %xmm2      # (0.85 - beta) / 0.1
    maxsd %xmm9, %xmm2
    minsd %xmm10, %xmm2     # clamp to [0,1]
    
    # Compute second term: (0.75 - z) / 0.5 capped at 1
    movsd %xmm5, %xmm3
    subsd %xmm2, %xmm3      # 0.75 - z
    movsd .L_const_05(%rip), %xmm15
    divsd %xmm15, %xmm3     # (0.75 - z) / 0.5
    minsd %xmm10, %xmm3     # cap at 1
    
    # Take max of the two terms
    maxsd %xmm2, %xmm3
    
    # If condition true, use result; otherwise use 1.0
    blendvpd %xmm1, %xmm3, %xmm10  # blend with 1.0
    movsd %xmm10, %xmm11    # value for this j
    
    # Update min_val
    minsd %xmm11, %xmm0
    
    inc %rcx
    jmp .L_loop_j
    
.L_j_done:
    # Store flat[i] = min_val
    mov $8, %rdx
    imul %r15, %rdx
    movsd %xmm0, (%r14,%rdx)
    
    inc %r15
    jmp .L_loop_i
    
.L_return:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.L_const_085: .double 0.85
.L_const_075: .double 0.75
.L_const_025: .double 0.25
.L_const_001: .double 0.01
.L_const_05:  .double 0.5
.L_const_0:   .double 0.0
.L_const_1:   .double 1.0
.L_const_1e_99: .double 1e-99
.L_abs_mask:  .quad 0x7fffffffffffffff
              .quad 0x7fffffffffffffff
