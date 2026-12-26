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
    
    xor %r15, %r15           # r15 = i (loop counter)
    
.L_loop_i:
    cmp %r15, %r12
    jge .L_return
    
    # Initialize min_val to 1.0
    movsd .L_const_1(%rip), %xmm0      # min_val = 1.0
    
    # Process j = i-1, i, i+1
    xor %rcx, %rcx           # rcx = j loop counter (0, 1, 2)
    
.L_loop_j:
    cmp $3, %rcx
    jge .L_j_done
    
    # j = i - 1 + rcx
    mov %r15, %rax
    sub $1, %rax
    add %rcx, %rax           # rax = j
    
    # Get pressures and velocities for cells j-2, j-1, j, j+1, j+2
    
    # Pressure of cell j-2: offset = 56*(j-2+3) + 32 = 56*(j+1) + 32
    mov %rax, %rbx
    sub $2, %rbx
    add $3, %rbx
    lea (%r13,%rbx,8), %r10
    movsd -56(%r10), %xmm11  # pressure of j-2
    
    # Pressure of cell j-1: offset = 56*(j-1+3) + 32 = 56*(j+2) + 32
    mov %rax, %rbx
    sub $1, %rbx
    add $3, %rbx
    lea (%r13,%rbx,8), %r10
    movsd 0(%r10), %xmm12    # pressure of j-1
    movsd -24(%r10), %xmm3   # vx of j-1
    
    # Pressure of cell j: offset = 56*(j+3) + 32
    mov %rax, %rbx
    add $3, %rbx
    lea (%r13,%rbx,8), %r10
    movsd 0(%r10), %xmm1     # pressure of j
    movsd -24(%r10), %xmm2   # gamma of j (at offset 40)
    
    # Pressure of cell j+1: offset = 56*(j+4) + 32
    mov %rax, %rbx
    add $1, %rbx
    add $3, %rbx
    lea (%r13,%rbx,8), %r10
    movsd 0(%r10), %xmm13    # pressure of j+1
    movsd -24(%r10), %xmm4   # vx of j+1
    
    # Pressure of cell j+2: offset = 56*(j+5) + 32
    mov %rax, %rbx
    add $2, %rbx
    add $3, %rbx
    lea (%r13,%rbx,8), %r10
    movsd 0(%r10), %xmm14    # pressure of j+2
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm13, %xmm5
    subsd %xmm12, %xmm5
    andpd .L_abs_mask(%rip), %xmm5   # abs
    
    # denominator for beta = |p[j+2] - p[j-2]|
    movsd %xmm14, %xmm6
    subsd %xmm11, %xmm6
    andpd .L_abs_mask(%rip), %xmm6
    
    # beta = d / max(denominator, 1e-99)
    movsd .L_const_1e_99(%rip), %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7      # beta
    
    # z = d / (gamma * pressure[j])
    movsd %xmm2, %xmm8
    mulsd %xmm1, %xmm8      # gamma * p[j]
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9      # z
    
    # Check if vx[j+1] < vx[j-1]
    comisd %xmm3, %xmm4
    jge .L_velocity_not_decreasing
    
    # Velocity is decreasing
    # Compute first term: (0.85 - beta) / 0.1 clamped to [0,1]
    movsd .L_const_085(%rip), %xmm10
    subsd %xmm7, %xmm10     # 0.85 - beta
    movsd .L_const_001(%rip), %xmm11
    divsd %xmm11, %xmm10    # (0.85 - beta) / 0.01
    maxsd .L_const_0(%rip), %xmm10
    minsd .L_const_1(%rip), %xmm10  # clamp to [0,1]
    
    # Compute second term: (0.75 - z) / 0.5 capped at 1
    movsd .L_const_075(%rip), %xmm11
    subsd %xmm9, %xmm11     # 0.75 - z
    movsd .L_const_05(%rip), %xmm12
    divsd %xmm12, %xmm11    # (0.75 - z) / 0.5
    minsd .L_const_1(%rip), %xmm11  # cap at 1
    
    # Take max of the two terms
    maxsd %xmm10, %xmm11
    movsd %xmm11, %xmm10    # value for this j
    
    jmp .L_j_continue
    
.L_velocity_not_decreasing:
    # Use 1.0
    movsd .L_const_1(%rip), %xmm10
    
.L_j_continue:
    # Update min_val
    minsd %xmm10, %xmm0
    
    inc %rcx
    jmp .L_loop_j
    
.L_j_done:
    # Store flat[i] = min_val
    mov %r15, %rax
    movsd %xmm0, (%r14,%rax,8)
    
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
