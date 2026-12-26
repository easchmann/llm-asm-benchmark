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
    sub $64, %rsp
    
    # Save arguments
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13      # r13 = q
    mov %rdx, %r14      # r14 = flat
    
    # Constants
    movsd .LC_eta(%rip), %xmm0
    movsd %xmm0, -8(%rbp)   # [rbp-8] = eta = 1e-99
    
    movsd .LC_0p85(%rip), %xmm0
    movsd %xmm0, -16(%rbp)  # [rbp-16] = 0.85
    
    movsd .LC_0p75(%rip), %xmm0
    movsd %xmm0, -24(%rbp)  # [rbp-24] = 0.75
    
    movsd .LC_0p25(%rip), %xmm0
    movsd %xmm0, -32(%rbp)  # [rbp-32] = 0.25
    
    xor %r15, %r15       # r15 = i (loop counter)
    
.loop_i:
    cmp %r12, %r15
    jge .loop_i_end
    
    # Compute flat[i]
    # We need f_{i-1}, f_i, f_{i+1}
    
    # Initialize min_f to 1.0
    movsd .LC_1p0(%rip), %xmm15    # xmm15 = 1.0 (min_f)
    
    # j loop: j = i-1, i, i+1
    mov $-1, %rbx       # j = i-1
    
.loop_j:
    cmp $2, %rbx
    jg .loop_j_end
    
    # j ranges from i-1 to i+1
    mov %r15, %rax
    add %rbx, %rax      # rax = cell index j (relative to cell 0)
    
    # Get indices for array access: cell k corresponds to q[7*(k+3)+v]
    mov %rax, %rcx
    add $3, %rcx        # rcx = j + 3 (offset for guard cells)
    
    # Access q for cells j-1, j, j+1, j-2, j+2
    mov %rcx, %r8
    sub $1, %r8         # j-1 index
    mov %rcx, %r9
    add $1, %r9         # j+1 index
    mov %rcx, %r10
    sub $2, %r10        # j-2 index
    mov %rcx, %r11
    add $2, %r11        # j+2 index
    
    # p_j values at indices
    # pressure is at offset 4 in each cell
    movsd 56(%r13,%rcx,8), %xmm0    # p_j (q[7*rcx+4])
    movsd 56(%r13,%r9,8), %xmm1     # p_{j+1} (q[7*r9+4])
    movsd 56(%r13,%r8,8), %xmm2     # p_{j-1} (q[7*r8+4])
    movsd 56(%r13,%r11,8), %xmm3    # p_{j+2} (q[7*r11+4])
    movsd 56(%r13,%r10,8), %xmm4    # p_{j-2} (q[7*r10+4])
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd %xmm2, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    movsd %xmm1, -40(%rbp)          # [rbp-40] = Delta p_j
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    subsd %xmm4, %xmm3
    andpd .LC_abs_mask(%rip), %xmm3
    movsd -8(%rbp), %xmm5           # eta
    maxsd %xmm5, %xmm3              # max(eta, |p_{j+2} - p_{j-2}|)
    movsd -40(%rbp), %xmm6
    divsd %xmm3, %xmm6
    movsd %xmm6, -48(%rbp)          # [rbp-48] = b_j
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    # gamma is at offset 5 in each cell
    movsd 40(%r13,%rcx,8), %xmm7    # gamma_j (q[7*rcx+5])
    mulsd %xmm0, %xmm7              # gamma_j * p_j
    movsd -40(%rbp), %xmm6
    divsd %xmm7, %xmm6
    movsd %xmm6, -56(%rbp)          # [rbp-56] = Z_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / (0.85 - 0.75)))
    movsd -16(%rbp), %xmm5          # 0.85
    movsd -48(%rbp), %xmm6
    subsd %xmm6, %xmm5              # 0.85 - b_j
    movsd .LC_0p1(%rip), %xmm7      # 0.1 = 0.85 - 0.75
    divsd %xmm7, %xmm5              # (0.85 - b_j) / 0.1
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5              # max(0, ...)
    movsd .LC_1p0(%rip), %xmm6
    minsd %xmm6, %xmm5              # min(1, ...)
    movsd %xmm5, -64(%rbp)          # [rbp-64] = a_j
    
    # Check if u_{j+1} < u_{j-1}
    # x-velocity is at offset 1 in each cell
    movsd 8(%r13,%r9,8), %xmm5      # u_{j+1} (q[7*r9+1])
    movsd 8(%r13,%r8,8), %xmm6      # u_{j-1} (q[7*r8+1])
    ucomisd %xmm6, %xmm5
    jae .no_compression              # if not (u_{j+1} < u_{j-1})
    
    # u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j) / (0.75 - 0.25)))
    movsd -24(%rbp), %xmm7          # 0.75
    movsd -56(%rbp), %xmm6
    subsd %xmm6, %xmm7              # 0.75 - Z_j
    movsd .LC_0p5(%rip), %xmm6      # 0.5 = 0.75 - 0.25
    divsd %xmm6, %xmm7              # (0.75 - Z_j) / 0.5
    movsd .LC_1p0(%rip), %xmm6
    minsd %xmm6, %xmm7              # min(1, ...)
    movsd -64(%rbp), %xmm6
    maxsd %xmm6, %xmm7              # max(a_j, ...)
    movsd %xmm7, -48(%rbp)          # [rbp-48] = f_j
    jmp .f_j_done
    
.no_compression:
    # f_j = 1
    movsd .LC_1p0(%rip), %xmm7
    movsd %xmm7, -48(%rbp)
    
.f_j_done:
    # Update min_f = min(min_f, f_j)
    movsd -48(%rbp), %xmm7
    minsd %xmm7, %xmm15
    
    inc %rbx
    jmp .loop_j
    
.loop_j_end:
    # Store flat[i] = min_f
    movsd %xmm15, (%r14,%r15,8)
    
    inc %r15
    jmp .loop_i
    
.loop_i_end:
    add $64, %rsp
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
    .quad 0x7fffffffffffffff
