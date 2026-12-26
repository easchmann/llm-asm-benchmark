.globl spark_flattening
.p2align 4
spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    # Check n >= 1
    cmp $1, %rdi
    jl .Ldone
    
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
    
.Louter_loop:
    cmp %r15, %r12
    jle .Ldone_restore
    
    # m = 1.0 initially
    movsd .Lone(%rip), %xmm0  # m in xmm0
    
    # Inner loop over j = i-1, i, i+1
    mov %r15, %rbx
    sub $1, %rbx            # rbx = i - 1
    
.Linner_loop:
    # j ranges from i-1 to i+1 (3 iterations)
    cmp $3, %rbx
    jge .Linner_done
    
    # Calculate indices into q array
    # Cell index j maps to q array index 7*(j+3)
    mov %rbx, %rax
    add $3, %rax            # rax = j + 3
    imul $7, %rax           # rax = 7*(j+3)
    
    # Load pressure values for j-1, j, j+1, j-2, j+2
    mov %rax, %rcx
    sub $7, %rcx            # q index for j-1
    movsd (%r13,%rcx,8), %xmm1  # p[j-1]
    
    movsd (%r13,%rax,8), %xmm2  # p[j]
    
    mov %rax, %rcx
    add $7, %rcx            # q index for j+1
    movsd (%r13,%rcx,8), %xmm3  # p[j+1]
    
    mov %rax, %rcx
    sub $14, %rcx           # q index for j-2
    movsd (%r13,%rcx,8), %xmm4  # p[j-2]
    
    mov %rax, %rcx
    add $14, %rcx           # q index for j+2
    movsd (%r13,%rcx,8), %xmm5  # p[j+2]
    
    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm1, %xmm3
    movsd %xmm3, %xmm6
    andpd .Lmask_abs(%rip), %xmm6  # d1 in xmm6
    
    # d2 = |p[j+2] - p[j-2]|
    subsd %xmm4, %xmm5
    movsd %xmm5, %xmm7
    andpd .Lmask_abs(%rip), %xmm7  # d2 in xmm7
    
    # beta = d1 / max(d2, 1e-99)
    movsd .Lmin_d2(%rip), %xmm8
    maxsd %xmm7, %xmm8
    divsd %xmm8, %xmm6     # beta in xmm6
    
    # Load gamma[j] and u[j]
    mov %rax, %rcx
    add $5, %rcx            # gamma is at offset 5 in cell
    movsd (%r13,%rcx,8), %xmm9  # gamma[j]
    
    mov %rax, %rcx
    add $1, %rcx            # u (x-velocity) is at offset 1 in cell
    movsd (%r13,%rcx,8), %xmm10 # u[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm2, %xmm11
    mulsd %xmm9, %xmm11
    divsd %xmm11, %xmm6    # z in xmm6 (reuse d1 location)
    
    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd .L085(%rip), %xmm11
    subsd %xmm6, %xmm11    # 0.85 - beta (xmm6 now has z, beta was used)
    
    # Recalculate beta for this computation
    mov %rax, %rcx
    sub $7, %rcx
    movsd (%r13,%rcx,8), %xmm1  # p[j-1]
    mov %rax, %rcx
    add $7, %rcx
    movsd (%r13,%rcx,8), %xmm3  # p[j+1]
    subsd %xmm1, %xmm3
    andpd .Lmask_abs(%rip), %xmm3  # d1 again
    
    mov %rax, %rcx
    sub $14, %rcx
    movsd (%r13,%rcx,8), %xmm4  # p[j-2]
    mov %rax, %rcx
    add $14, %rcx
    movsd (%r13,%rcx,8), %xmm5  # p[j+2]
    subsd %xmm4, %xmm5
    andpd .Lmask_abs(%rip), %xmm5  # d2 again
    
    movsd .Lmin_d2(%rip), %xmm8
    maxsd %xmm5, %xmm8
    divsd %xmm8, %xmm3     # beta in xmm3
    
    movsd .L085(%rip), %xmm11
    subsd %xmm3, %xmm11    # 0.85 - beta
    movsd .L01(%rip), %xmm12   # 0.1 = 0.85 - 0.75
    divsd %xmm12, %xmm11
    
    movsd .Lzero(%rip), %xmm4
    movsd .Lone(%rip), %xmm5
    maxsd %xmm4, %xmm11
    minsd %xmm5, %xmm11    # f in xmm11
    
    # Check if u[j+1] < u[j-1]
    mov %rax, %rcx
    add $8, %rcx            # u[j+1]
    movsd (%r13,%rcx,8), %xmm12
    
    mov %rax, %rcx
    sub $6, %rcx            # u[j-1]
    movsd (%r13,%rcx,8), %xmm13
    
    ucomisd %xmm13, %xmm12
    jae .Lbranch_else
    
    # If u[j+1] < u[j-1]:
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd .L075(%rip), %xmm14
    subsd %xmm6, %xmm14    # 0.75 - z
    movsd .L05(%rip), %xmm4    # 0.5 = 0.75 - 0.25
    divsd %xmm4, %xmm14
    minsd %xmm5, %xmm14
    maxsd %xmm11, %xmm14
    movsd %xmm14, %xmm11   # update f
    jmp .Lupdate_m
    
.Lbranch_else:
    # else: f = 1
    movsd .Lone(%rip), %xmm11
    
.Lupdate_m:
    # m = min(m, f)
    minsd %xmm11, %xmm0
    
    # Next j iteration
    add $1, %rbx
    jmp .Linner_loop
    
.Linner_done:
    # Store m to flat[i]
    movsd %xmm0, (%r14,%r15,8)
    
    add $1, %r15
    jmp .Louter_loop
    
.Ldone_restore:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.Ldone:
    ret

.section .rodata
.align 8
.Lzero: .double 0.0
.Lone: .double 1.0
.L085: .double 0.85
.L075: .double 0.75
.L01: .double 0.1
.L05: .double 0.5
.Lmin_d2: .double 1e-99
.Lmask_abs: .quad 0x7fffffffffffffff
