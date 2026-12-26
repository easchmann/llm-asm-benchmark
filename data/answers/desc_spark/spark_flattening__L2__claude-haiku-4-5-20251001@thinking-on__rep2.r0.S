.section .rodata
.align 8
const_eta: .double 1e-99
const_085: .double 0.85
const_075: .double 0.75
const_025: .double 0.25
const_010: .double 0.10
const_050: .double 0.50
const_one: .double 1.0
const_zero: .double 0.0

.text
.globl spark_flattening

spark_flattening:
    # rdi = n
    # rsi = q (pointer to double array)
    # rdx = flat (pointer to double array)
    
    xor %rcx, %rcx  # i = 0
    
loop_i:
    cmp %rdi, %rcx
    jge done
    
    movsd const_one(%rip), %xmm9  # f_min = 1.0
    mov $-1, %r8d                 # j_offset = -1
    
loop_j:
    cmp $2, %r8d
    jge next_i
    
    # j = i + j_offset
    movsx %r8d, %r8   # Sign-extend j_offset to 64-bit
    mov %rcx, %r9
    add %r8, %r9      # r9 = j = i + j_offset
    
    # base index for cell j: 7*(j+3)
    lea 3(%r9), %r10
    imul $7, %r10
    
    # Load p_{j-1}, p_{j+1}, p_{j-2}, p_{j+2}
    mov %r10, %rax
    sub $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm0  # p_{j-1}
    
    mov %r10, %rax
    add $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm1  # p_{j+1}
    
    mov %r10, %rax
    sub $14, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm2  # p_{j-2}
    
    mov %r10, %rax
    add $14, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm3  # p_{j+2}
    
    # Compute delta_p = |p_{j+1} - p_{j-1}|
    movsd %xmm1, %xmm4
    subsd %xmm0, %xmm4           # xmm4 = p_{j+1} - p_{j-1}
    movsd %xmm4, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6           # xmm6 = -xmm4
    maxsd %xmm6, %xmm4           # xmm4 = |delta_p|
    
    # Compute |p_{j+2} - p_{j-2}|
    movsd %xmm3, %xmm5
    subsd %xmm2, %xmm5           # xmm5 = p_{j+2} - p_{j-2}
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7           # xmm7 = -xmm5
    maxsd %xmm7, %xmm5           # xmm5 = |p_{j+2} - p_{j-2}|
    
    # Compute b_j = delta_p / max(eta, |p_{j+2} - p_{j-2}|)
    movsd const_eta(%rip), %xmm6
    maxsd %xmm6, %xmm5           # xmm5 = max(eta, |p_{j+2} - p_{j-2}|)
    movsd %xmm4, %xmm6           # xmm6 = delta_p
    divsd %xmm5, %xmm6           # xmm6 = b_j
    
    # Load p_j and gamma_j
    mov %r10, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm0  # p_j
    
    mov %r10, %rax
    add $5, %rax
    movsd (%rsi, %rax, 8), %xmm1  # gamma_j
    
    # Compute Z_j = delta_p / (gamma_j * p_j)
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2           # xmm2 = gamma_j * p_j
    movsd %xmm4, %xmm3           # xmm3 = delta_p
    divsd %xmm2, %xmm3           # xmm3 = Z_j
    
    # Compute a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd const_085(%rip), %xmm0
    subsd %xmm6, %xmm0           # xmm0 = 0.85 - b_j
    movsd const_010(%rip), %xmm2
    divsd %xmm2, %xmm0           # xmm0 = (0.85 - b_j) / 0.10
    movsd const_one(%rip), %xmm2
    minsd %xmm2, %xmm0           # xmm0 = min(1.0, ...)
    movsd const_zero(%rip), %xmm2
    maxsd %xmm2, %xmm0           # xmm0 = a_j
    
    # Load u_{j-1} and u_{j+1}
    mov %r10, %rax
    sub $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm1  # u_{j-1}
    
    mov %r10, %rax
    add $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm2  # u_{j+1}
    
    # Check if u_{j+1} < u_{j-1}
    ucomisd %xmm1, %xmm2
    jae else_case
    
    # u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    movsd const_075(%rip), %xmm1
    subsd %xmm3, %xmm1           # xmm1 = 0.75 - Z_j
    movsd const_050(%rip), %xmm2
    divsd %xmm2, %xmm1           # xmm1 = (0.75 - Z_j) / 0.50
    movsd const_one(%rip), %xmm2
    minsd %xmm2, %xmm1           # xmm1 = min(1.0, ...)
    maxsd %xmm0, %xmm1           # xmm1 = max(a_j, ...)
    jmp update_min
    
else_case:
    # u_{j+1} >= u_{j-1}: f_j = 1.0
    movsd const_one(%rip), %xmm1
    
update_min:
    # f_min = min(f_min, f_j)
    minsd %xmm1, %xmm9
    
    inc %r8d
    jmp loop_j
    
next_i:
    # Store flat[i] = f_min
    movsd %xmm9, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp loop_i
    
done:
    ret
