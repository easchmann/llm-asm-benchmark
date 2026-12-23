.section .rodata
.align 8
eta_value:
    .double 1e-99

const_085_value:
    .double 0.85

const_075_value:
    .double 0.75

const_025_value:
    .double 0.25

const_01_value:
    .double 0.1

const_05_value:
    .double 0.5

const_1_value:
    .double 1.0

.text
.globl ni_flattening
ni_flattening:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # rdx = flat (pointer to output)
    
    testq %rdi, %rdi
    jle .done
    
    # Load constants into xmm registers
    movsd eta_value(%rip), %xmm15
    movsd const_085_value(%rip), %xmm14
    movsd const_075_value(%rip), %xmm13
    movsd const_025_value(%rip), %xmm12
    movsd const_01_value(%rip), %xmm11
    movsd const_05_value(%rip), %xmm10
    movsd const_1_value(%rip), %xmm9
    
    xorq %rcx, %rcx  # loop counter for cell i
    
.loop:
    cmpq %rdi, %rcx
    jge .done
    
    # Compute byte offset: 56*i
    movq %rcx, %rax
    imulq $56, %rax
    
    # Load all required values
    # Cell i is at q index (i+2), so base is 7*(i+2)
    movsd 88(%rsi, %rax), %xmm0   # p_{i-1} at q[7*(i+1)+4]
    movsd 200(%rsi, %rax), %xmm1  # p_{i+1} at q[7*(i+3)+4]
    movsd 32(%rsi, %rax), %xmm2   # p_{i-2} at q[7*i+4]
    movsd 256(%rsi, %rax), %xmm3  # p_{i+2} at q[7*(i+4)+4]
    movsd 144(%rsi, %rax), %xmm4  # p_i at q[7*(i+2)+4]
    movsd 120(%rsi, %rax), %xmm5  # u_i at q[7*(i+2)+1]
    movsd 176(%rsi, %rax), %xmm6  # u_{i+1} at q[7*(i+3)+1]
    movsd 152(%rsi, %rax), %xmm7  # gamma_i at q[7*(i+2)+5]
    
    # Compute Delta p_i = |p_{i+1} - p_{i-1}|
    subsd %xmm0, %xmm1            # xmm1 = p_{i+1} - p_{i-1}
    movsd %xmm1, %xmm0            # copy for abs
    xorpd %xmm0, %xmm0            # xmm0 = 0
    subsd %xmm1, %xmm0            # xmm0 = -xmm1
    maxsd %xmm0, %xmm1            # xmm1 = |p_{i+1} - p_{i-1}|
    
    # Compute |p_{i+2} - p_{i-2}|
    subsd %xmm2, %xmm3            # xmm3 = p_{i+2} - p_{i-2}
    movsd %xmm3, %xmm0            # copy for abs
    xorpd %xmm0, %xmm0            # xmm0 = 0
    subsd %xmm3, %xmm0            # xmm0 = -xmm3
    maxsd %xmm0, %xmm3            # xmm3 = |p_{i+2} - p_{i-2}|
    
    # Compute max(eta, |p_{i+2} - p_{i-2}|)
    maxsd %xmm15, %xmm3
    
    # Compute b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd %xmm1, %xmm8            # save Delta p_i
    divsd %xmm3, %xmm1            # xmm1 = b_i
    
    # Compute Z_i = Delta p_i / (gamma_i * p_i)
    mulsd %xmm4, %xmm7            # xmm7 = gamma_i * p_i
    movsd %xmm8, %xmm0            # xmm0 = Delta p_i
    divsd %xmm7, %xmm0            # xmm0 = Z_i
    
    # Compute a_i = max(0, min(1, (0.85 - b_i) / 0.1))
    movsd %xmm14, %xmm2
    subsd %xmm1, %xmm2            # xmm2 = 0.85 - b_i
    divsd %xmm11, %xmm2           # xmm2 = (0.85 - b_i) / 0.1
    minsd %xmm9, %xmm2            # xmm2 = min(1, (0.85 - b_i) / 0.1)
    xorpd %xmm3, %xmm3            # xmm3 = 0
    maxsd %xmm3, %xmm2            # xmm2 = max(0, ...) = a_i
    
    # Check if u_{i+1} < u_i
    comisd %xmm5, %xmm6           # compare u_{i+1} with u_i
    jae .else_case                # if u_{i+1} >= u_i, jump to else
    
    # Case: u_{i+1} < u_i
    # f_i = max(a_i, min(1, (0.75 - Z_i) / 0.5))
    movsd %xmm13, %xmm3
    subsd %xmm0, %xmm3            # xmm3 = 0.75 - Z_i
    divsd %xmm10, %xmm3           # xmm3 = (0.75 - Z_i) / 0.5
    minsd %xmm9, %xmm3            # xmm3 = min(1, (0.75 - Z_i) / 0.5)
    maxsd %xmm2, %xmm3            # xmm3 = max(a_i, ...) = f_i
    movsd %xmm3, (%rdx, %rcx, 8)  # flat[i] = f_i
    jmp .next_iteration
    
.else_case:
    # Case: u_{i+1} >= u_i, f_i = 1
    movsd %xmm9, (%rdx, %rcx, 8)  # flat[i] = 1
    
.next_iteration:
    incq %rcx
    jmp .loop
    
.done:
    ret
