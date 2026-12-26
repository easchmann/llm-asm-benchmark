.section .rodata
.align 8
const_1_0: .double 1.0
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_1: .double 0.1
const_0_5: .double 0.5
const_eta: .double 1e-99

.section .text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    push %rbp
    mov %rsp, %rbp
    
    # rdi = n, rsi = q, rdx = flat
    test %rdi, %rdi
    jle .done
    
    xor %rcx, %rcx  # rcx = i (loop counter)
    
.loop:
    cmp %rdi, %rcx      # FIXED: compute i - n
    jge .done           # jump if i >= n
    
    # Calculate byte offsets for cells in q array
    # Each cell is 7 doubles = 56 bytes
    mov %rcx, %r8
    imul $56, %r8       # r8 = i*56 (cell i in q array)
    
    mov %rcx, %r9
    add $56, %r9        # r9 = i*56 + 56 = (i+1)*56
    
    mov %rcx, %r10
    add $112, %r10      # r10 = i*56 + 112 = (i+2)*56
    
    mov %rcx, %r11
    add $168, %r11      # r11 = i*56 + 168 = (i+3)*56
    
    mov %rcx, %rax
    add $224, %rax      # rax = i*56 + 224 = (i+4)*56
    
    # Load pressures (offset 32 = 4*8 within cell)
    movsd 32(%rsi,%r8), %xmm0   # p_{i-2}
    movsd 32(%rsi,%r9), %xmm1   # p_{i-1}
    movsd 32(%rsi,%r10), %xmm2  # p_i
    movsd 32(%rsi,%r11), %xmm3  # p_{i+1}
    movsd 32(%rsi,%rax), %xmm4  # p_{i+2}
    
    # Load velocities (offset 8 = 1*8 within cell)
    movsd 8(%rsi,%r10), %xmm5   # u_i
    movsd 8(%rsi,%r11), %xmm6   # u_{i+1}
    
    # Load gamma (offset 40 = 5*8 within cell)
    movsd 40(%rsi,%r10), %xmm7  # gamma_i
    
    # Compute Delta p_i = |p_{i+1} - p_{i-1}|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8          # xmm8 = p_{i+1} - p_{i-1}
    movsd %xmm8, %xmm10
    xorpd %xmm11, %xmm11
    subsd %xmm10, %xmm11        # xmm11 = -(p_{i+1} - p_{i-1})
    maxsd %xmm11, %xmm8         # xmm8 = |p_{i+1} - p_{i-1}|
    
    # Compute |p_{i+2} - p_{i-2}|
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    movsd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    subsd %xmm10, %xmm11
    maxsd %xmm11, %xmm9
    
    # Compute b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd const_eta(%rip), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10         # xmm10 = b_i
    
    # Compute Z_i = Delta p_i / (gamma_i * p_i)
    movsd %xmm7, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm8, %xmm12
    divsd %xmm11, %xmm12        # xmm12 = Z_i
    
    # Compute a_i = max(0, min(1, (0.85 - b_i) / 0.1))
    movsd const_0_85(%rip), %xmm9
    movsd %xmm9, %xmm11
    subsd %xmm10, %xmm11        # xmm11 = 0.85 - b_i
    
    movsd const_0_1(%rip), %xmm13
    divsd %xmm13, %xmm11
    
    movsd const_1_0(%rip), %xmm13
    minsd %xmm13, %xmm11
    
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11        # xmm11 = a_i
    
    # Compute conditional value: max(a_i, min(1, (0.75 - Z_i) / 0.5))
    movsd const_0_75(%rip), %xmm9
    movsd %xmm9, %xmm13
    subsd %xmm12, %xmm13        # xmm13 = 0.75 - Z_i
    
    movsd const_0_5(%rip), %xmm14
    divsd %xmm14, %xmm13
    
    movsd const_1_0(%rip), %xmm14
    minsd %xmm14, %xmm13
    
    maxsd %xmm11, %xmm13        # xmm13 = conditional value
    
    # Check condition: u_{i+1} < u_i (equivalently u_i > u_{i+1})
    ucomisd %xmm6, %xmm5        # Compare u_i with u_{i+1}
    jbe .else_case              # Jump if u_i <= u_{i+1}
    
    # Fall through: use conditional value
    movsd %xmm13, (%rdx,%rcx,8)
    jmp .next_iter
    
.else_case:
    # Use 1.0
    movsd const_1_0(%rip), %xmm9
    movsd %xmm9, (%rdx,%rcx,8)
    
.next_iter:
    inc %rcx
    jmp .loop
    
.done:
    pop %rbp
    ret
