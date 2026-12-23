.globl spark_flattening
.p2align 4
spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    # Check n >= 1
    cmp $1, %rdi
    jl done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # r12 = n
    # r13 = q
    # r14 = flat
    # r15 = loop counter (i)
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    xor %r15, %r15
    
outer_loop:
    cmp %r15, %r12
    jle done_restore
    
    # m = 1.0 initially
    movsd one(%rip), %xmm0  # m in xmm0
    
    # Inner loop over j = i-1, i, i+1
    mov %r15, %rbx
    sub $1, %rbx            # rbx = i - 1
    xor %r8, %r8            # r8 = iteration counter
    
inner_loop:
    # j ranges from i-1 to i+1 (3 iterations)
    cmp $3, %r8
    jge inner_done
    
    # Calculate j value
    mov %r15, %rax
    add %r8, %rax
    sub $1, %rax            # rax = i - 1 + iteration
    
    # Calculate indices into q array
    # Cell index j maps to q array index 7*(j+3)
    mov %rax, %rcx
    add $3, %rcx            # rcx = j + 3
    imul $56, %rcx          # rcx = 8*7*(j+3) for byte offset
    shr $3, %rcx            # Actually use 7*(j+3) as multiplier for movsd
    
    # Better approach: calculate 7*(j+3) directly
    mov %rax, %rcx
    add $3, %rcx            # rcx = j + 3
    lea (%r13, %rcx, 8), %r9   # r9 = q + (j+3)*8
    lea -56(%r9), %r10      # r10 = q + (j+3)*8 - 56 (for j-2 offset)
    
    # Load pressure values
    # Pressure is at offset 4 in the cell (indices 0-6: rho, u, v, w, p, gamma, e)
    movsd 32(%r9), %xmm1   # p[j-1] at 7*(j+2)+4 = (j+3)*7-3, but offset by 32 from base
    movsd 32(%r9), %xmm2   # Wait, let me recalculate
    
    # Actually, for cell j, base is at q + 7*(j+3)*sizeof(double)
    # Pressure is element 4, so q + 8*(7*(j+3) + 4)
    
    mov %rax, %rcx
    add $3, %rcx            # j + 3
    imul $7, %rcx           # 7*(j+3)
    add $4, %rcx            # 7*(j+3) + 4
    movsd (%r13, %rcx, 8), %xmm2   # p[j]
    
    mov %rax, %rcx
    add $2, %rcx            # j - 1 + 3 = j + 2
    imul $7, %rcx           # 7*(j+2)
    add $4, %rcx            # 7*(j+2) + 4
    movsd (%r13, %rcx, 8), %xmm1   # p[j-1]
    
    mov %rax, %rcx
    add $4, %rcx            # j + 1 + 3 = j + 4
    imul $7, %rcx           # 7*(j+4)
    add $4, %rcx            # 7*(j+4) + 4
    movsd (%r13, %rcx, 8), %xmm3   # p[j+1]
    
    mov %rax, %rcx
    add $1, %rcx            # j - 2 + 3 = j + 1
    imul $7, %rcx           # 7*(j+1)
    add $4, %rcx            # 7*(j+1) + 4
    movsd (%r13, %rcx, 8), %xmm4   # p[j-2]
    
    mov %rax, %rcx
    add $5, %rcx            # j + 2 + 3 = j + 5
    imul $7, %rcx           # 7*(j+5)
    add $4, %rcx            # 7*(j+5) + 4
    movsd (%r13, %rcx, 8), %xmm5   # p[j+2]
    
    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm1, %xmm3
    movsd %xmm3, %xmm6
    andpd mask_abs(%rip), %xmm6  # d1 in xmm6
    
    # d2 = |p[j+2] - p[j-2]|
    subsd %xmm4, %xmm5
    movsd %xmm5, %xmm7
    andpd mask_abs(%rip), %xmm7  # d2 in xmm7
    
    # beta = d1 / max(d2, 1e-99)
    movsd min_d2(%rip), %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm6, %xmm14    # save d1
    divsd %xmm8, %xmm6     # beta in xmm6
    
    # Load gamma[j] and u values
    mov %rax, %rcx
    add $3, %rcx            # j + 3
    imul $7, %rcx           # 7*(j+3)
    add $5, %rcx            # 7*(j+3) + 5 for gamma
    movsd (%r13, %rcx, 8), %xmm9  # gamma[j]
    
    mov %rax, %rcx
    add $3, %rcx            # j + 3
    imul $7, %rcx           # 7*(j+3)
    add $1, %rcx            # 7*(j+3) + 1 for u
    movsd (%r13, %rcx, 8), %xmm10 # u[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm2, %xmm11
    mulsd %xmm9, %xmm11
    movsd %xmm14, %xmm12   # d1
    divsd %xmm11, %xmm12   # z in xmm12
    
    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd val085(%rip), %xmm11
    subsd %xmm6, %xmm11    # 0.85 - beta
    movsd val01(%rip), %xmm13   # 0.1 = 0.85 - 0.75
    divsd %xmm13, %xmm11
    
    movsd zero(%rip), %xmm4
    movsd one(%rip), %xmm5
    maxsd %xmm4, %xmm11
    minsd %xmm5, %xmm11    # f in xmm11
    
    # Check if u[j+1] < u[j-1]
    mov %rax, %rcx
    add $4, %rcx            # j + 1 + 3 = j + 4
    imul $7, %rcx           # 7*(j+4)
    add $1, %rcx            # 7*(j+4) + 1 for u
    movsd (%r13, %rcx, 8), %xmm3  # u[j+1]
    
    mov %rax, %rcx
    add $2, %rcx            # j - 1 + 3 = j + 2
    imul $7, %rcx           # 7*(j+2)
    add $1, %rcx            # 7*(j+2) + 1 for u
    movsd (%r13, %rcx, 8), %xmm13 # u[j-1]
    
    ucomisd %xmm13, %xmm3
    jae branch_else
    
    # If u[j+1] < u[j-1]:
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd val075(%rip), %xmm14
    subsd %xmm12, %xmm14   # 0.75 - z
    movsd val05(%rip), %xmm4    # 0.5 = 0.75 - 0.25
    divsd %xmm4, %xmm14
    minsd %xmm5, %xmm14
    maxsd %xmm11, %xmm14
    movsd %xmm14, %xmm11   # update f
    jmp update_m
    
branch_else:
    # else: f = 1
    movsd one(%rip), %xmm11
    
update_m:
    # m = min(m, f)
    minsd %xmm11, %xmm0
    
    # Next j iteration
    add $1, %r8
    jmp inner_loop
    
inner_done:
    # Store m to flat[i]
    movsd %xmm0, (%r14,%r15,8)
    
    add $1, %r15
    jmp outer_loop
    
done_restore:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
done:
    ret

.section .rodata
.align 8
zero: .double 0.0
one: .double 1.0
val085: .double 0.85
val075: .double 0.75
val01: .double 0.1
val05: .double 0.5
min_d2: .double 1e-99
mask_abs: .quad 0x7fffffffffffffff
