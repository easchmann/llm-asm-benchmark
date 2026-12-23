.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to state array)
    # rdx = flat (pointer to output array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    # Save arguments
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13      # r13 = q
    mov %rdx, %r14      # r14 = flat
    
    xor %r15, %r15       # r15 = i (loop counter)
    
.loop_i:
    cmp %r12, %r15
    jge .loop_i_end
    
    # Initialize min_f to 1.0
    movsd .LC_1p0(%rip), %xmm15    # xmm15 = min_f
    
    # j loop: j = i-1, i, i+1
    mov $-1, %rbx       # j offset from i
    
.loop_j:
    cmp $2, %rbx
    jg .loop_j_end
    
    # Calculate actual cell index for j
    mov %r15, %rax
    add %rbx, %rax      # rax = i + (j offset) = actual cell index j
    
    # For cell k, array offset is 7*(k+3)
    # k-1: 7*(k+3-1) = 7*k + 14
    # k:   7*(k+3) = 7*k + 21
    # k+1: 7*(k+3+1) = 7*k + 28
    # k-2: 7*(k+3-2) = 7*k + 7
    # k+2: 7*(k+3+2) = 7*k + 35
    
    mov %rax, %rcx      # rcx = j (cell index)
    
    # Calculate array indices (in units of 7 doubles)
    mov %rcx, %r8
    sub $1, %r8         # j-1
    mov %rcx, %r9
    add $1, %r9         # j+1
    mov %rcx, %r10
    sub $2, %r10        # j-2
    mov %rcx, %r11
    add $2, %r11        # j+2
    
    # Get pressure values
    # p_j at q[7*j+4]
    imul $7, %rcx
    add $4, %rcx
    mov %rcx, %rax
    imul $8, %rax       # byte offset for p_j
    movsd (%r13,%rax), %xmm0        # p_j
    
    imul $7, %r9
    add $4, %r9
    mov %r9, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm1        # p_{j+1}
    
    imul $7, %r8
    add $4, %r8
    mov %r8, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm2        # p_{j-1}
    
    imul $7, %r11
    add $4, %r11
    mov %r11, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm3        # p_{j+2}
    
    imul $7, %r10
    add $4, %r10
    mov %r10, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm4        # p_{j-2}
    
    # Restore rcx = j for velocity and gamma calculations
    mov %r15, %rcx
    add %rbx, %rcx      # rcx = j again
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd %xmm2, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    movsd %xmm1, -8(%rbp)           # [rbp-8] = Delta p_j
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    subsd %xmm4, %xmm3
    andpd .LC_abs_mask(%rip), %xmm3
    movsd .LC_eta(%rip), %xmm5      # eta
    maxsd %xmm5, %xmm3              # max(eta, |p_{j+2} - p_{j-2}|)
    movsd -8(%rbp), %xmm6
    divsd %xmm3, %xmm6
    movsd %xmm6, -16(%rbp)          # [rbp-16] = b_j
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    # gamma is at field 5: q[7*j+5]
    mov %rcx, %rax
    imul $7, %rax
    add $5, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm7        # gamma_j
    
    # p_j is still in xmm0
    mulsd %xmm0, %xmm7              # gamma_j * p_j
    movsd -8(%rbp), %xmm6
    divsd %xmm7, %xmm6
    movsd %xmm6, -24(%rbp)          # [rbp-24] = Z_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd .LC_0p85(%rip), %xmm5     # 0.85
    movsd -16(%rbp), %xmm6
    subsd %xmm6, %xmm5              # 0.85 - b_j
    movsd .LC_0p1(%rip), %xmm7      # 0.1
    divsd %xmm7, %xmm5              # (0.85 - b_j) / 0.1
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5              # max(0, ...)
    movsd .LC_1p0(%rip), %xmm6
    minsd %xmm6, %xmm5              # min(1, ...)
    movsd %xmm5, -32(%rbp)          # [rbp-32] = a_j
    
    # Check if u_{j+1} < u_{j-1}
    # x-velocity is at field 1: q[7*k+1]
    mov %rcx, %rax
    imul $7, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm5        # u_j
    
    mov %rcx, %rax
    add $1, %rax
    imul $7, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm6        # u_{j+1}
    
    mov %rcx, %rax
    sub $1, %rax
    imul $7, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm7        # u_{j-1}
    
    ucomisd %xmm7, %xmm6
    jae .no_compression              # if not (u_{j+1} < u_{j-1})
    
    # u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd .LC_0p75(%rip), %xmm5     # 0.75
    movsd -24(%rbp), %xmm6
    subsd %xmm6, %xmm5              # 0.75 - Z_j
    movsd .LC_0p5(%rip), %xmm6      # 0.5
    divsd %xmm6, %xmm5              # (0.75 - Z_j) / 0.5
    movsd .LC_1p0(%rip), %xmm6
    minsd %xmm6, %xmm5              # min(1, ...)
    movsd -32(%rbp), %xmm6
    maxsd %xmm6, %xmm5              # max(a_j, ...)
    movsd %xmm5, -40(%rbp)          # [rbp-40] = f_j
    jmp .f_j_done
    
.no_compression:
    # f_j = 1
    movsd .LC_1p0(%rip), %xmm5
    movsd %xmm5, -40(%rbp)
    
.f_j_done:
    # Update min_f = min(min_f, f_j)
    movsd -40(%rbp), %xmm5
    minsd %xmm5, %xmm15
    
    inc %rbx
    jmp .loop_j
    
.loop_j_end:
    # Store flat[i] = min_f
    movsd %xmm15, (%r14,%r15,8)
    
    inc %r15
    jmp .loop_i
    
.loop_i_end:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_eta:
    .double 1e-99
.LC_1p0:
    .double 1.0
.LC_0p1:
    .double 0.1
.LC_0p5:
    .double 0.5
.LC_0p25:
    .double 0.25
.LC_0p75:
    .double 0.75
.LC_0p85:
    .double 0.85
.LC_abs_mask:
    .quad 0x7fffffffffffffff
