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
    movsd .L_const_1(%rip), %xmm0
    
    # Process j = i-1, i, i+1
    mov $-1, %rcx            # rcx = j offset (-1, 0, 1)
    
.L_loop_j:
    cmp $2, %rcx
    jg .L_j_done
    
    # j = i + rcx
    mov %r15, %rax
    add %rcx, %rax           # rax = j
    
    # Calculate base indices for accessing cells
    # For cell k, base index is 7*(k+3)
    
    # Get j-2
    mov %rax, %rbx
    sub $2, %rbx
    add $3, %rbx             # rbx = j-2+3 = j+1
    imul $56, %rbx           # multiply by 56 (7*8)
    movsd (%r13,%rbx), %xmm11      # pressure of j-2 (offset 0 is density)
    movsd 32(%r13,%rbx), %xmm11    # pressure of j-2 (at +32)
    
    # Get j-1
    mov %rax, %rbx
    sub $1, %rbx
    add $3, %rbx             # rbx = j-1+3 = j+2
    imul $56, %rbx           # multiply by 56
    movsd 32(%r13,%rbx), %xmm12    # pressure of j-1
    movsd 8(%r13,%rbx), %xmm3      # vx of j-1
    
    # Get j
    mov %rax, %rbx
    add $3, %rbx             # rbx = j+3
    imul $56, %rbx           # multiply by 56
    movsd 32(%r13,%rbx), %xmm1     # pressure of j
    movsd 40(%r13,%rbx), %xmm2     # gamma of j
    
    # Get j+1
    mov %rax, %rbx
    add $1, %rbx
    add $3, %rbx             # rbx = j+1+3 = j+4
    imul $56, %rbx           # multiply by 56
    movsd 32(%r13,%rbx), %xmm13    # pressure of j+1
    movsd 8(%r13,%rbx), %xmm4      # vx of j+1
    
    # Get j+2
    mov %rax, %rbx
    add $2, %rbx
    add $3, %rbx             # rbx = j+2+3 = j+5
    imul $56, %rbx           # multiply by 56
    movsd 32(%r13,%rbx), %xmm14    # pressure of j+2
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm13, %xmm5
    subsd %xmm12, %xmm5
    andpd .L_abs_mask(%rip), %xmm5
    
    # denominator for beta = |p[j+2] - p[j-2]|
    movsd %xmm14, %xmm6
    subsd %xmm11, %xmm6
    andpd .L_abs_mask(%rip), %xmm6
    
    # beta = d / max(denominator, 1e-99)
    movsd .L_const_1e_99(%rip), %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    
    # z = d / (gamma * pressure[j])
    movsd %xmm2, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    
    # Check if vx[j+1] < vx[j-1]
    comisd %xmm3, %xmm4
    jge .L_velocity_not_decreasing
    
    # Velocity is decreasing
    # Compute first term: (0.85 - beta) / 0.1 clamped to [0,1]
    movsd .L_const_085(%rip), %xmm10
    subsd %xmm7, %xmm10
    movsd .L_const_01(%rip), %xmm11
    divsd %xmm11, %xmm10
    maxsd .L_const_0(%rip), %xmm10
    minsd .L_const_1(%rip), %xmm10
    
    # Compute second term: (0.75 - z) / 0.5 capped at 1
    movsd .L_const_075(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd .L_const_05(%rip), %xmm12
    divsd %xmm12, %xmm11
    minsd .L_const_1(%rip), %xmm11
    
    # Take max of the two terms
    maxsd %xmm10, %xmm11
    movsd %xmm11, %xmm10
    
    jmp .L_j_continue
    
.L_velocity_not_decreasing:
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

.section .rodata
.L_const_085: .double 0.85
.L_const_075: .double 0.75
.L_const_025: .double 0.25
.L_const_01:  .double 0.1
.L_const_05:  .double 0.5
.L_const_0:   .double 0.0
.L_const_1:   .double 1.0
.L_const_1e_99: .double 1e-99
.L_abs_mask:  .quad 0x7fffffffffffffff
              .quad 0x7fffffffffffffff
