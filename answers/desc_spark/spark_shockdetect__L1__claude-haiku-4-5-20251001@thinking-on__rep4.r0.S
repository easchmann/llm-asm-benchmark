.section .text
.globl spark_shockdetect

spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments in registers
    mov r15, rdi        # r15 = n
    mov r13, rsi        # r13 = q
    mov r14, rdx        # r14 = shock
    movsd [rbp - 8], xmm0   # Save tiny on stack
    
    # Allocate (n+2)*8 bytes for c array on stack
    lea rax, [r15 + 2]
    mov r11, rax        # r11 = n+2 (for deallocation)
    imul rax, 8
    sub rsp, rax
    mov r12, rsp        # r12 points to c array
    
    # ============================================================
    # Phase 1: Compute speed of sound c for all cells j = -1 to n
    # ============================================================
    
    mov rcx, -1         # j = -1
    
.compute_c_loop:
    cmp rcx, r15
    jg .compute_c_done
    
    # Compute byte offset in q for cell j: 7*(j+1) doubles = 7*(j+1)*8 bytes
    mov rax, rcx
    add rax, 1
    imul rax, 7         # rax = 7*(j+1) in double units
    
    # Load rho[j] (offset 0), p[j] (offset 4), gamma[j] (offset 5)
    movsd xmm1, [r13 + rax*8]           # rho[j]
    movsd xmm2, [r13 + rax*8 + 32]      # p[j] at 4*8
    movsd xmm3, [r13 + rax*8 + 40]      # gamma[j] at 5*8
    
    # Load tiny and compute max(rho[j], tiny)
    movsd xmm0, [rbp - 8]
    maxsd xmm1, xmm0    # xmm1 = max(rho, tiny)
    
    # Compute c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    mulsd xmm3, xmm2    # xmm3 = gamma * p
    divsd xmm3, xmm1    # xmm3 = gamma * p / rho_clamped
    sqrtsd xmm3, xmm3   # xmm3 = sqrt(...)
    
    # Store c[j] at r12 + (j+1)*8
    mov rax, rcx
    add rax, 1
    movsd [r12 + rax*8], xmm3
    
    inc rcx
    jmp .compute_c_loop
    
.compute_c_done:
    
    # ============================================================
    # Phase 2: Compute shock detection for each cell i = 0 to n-1
    # ============================================================
    
    xor rcx, rcx        # i = 0
    
.compute_shock_loop:
    cmp rcx, r15
    jge .compute_shock_done
    
    # Load c[i-1], c[i], c[i+1]
    # c[j] stored at r12 + (j+1)*8, so:
    # c[i-1] at r12 + i*8, c[i] at r12 + (i+1)*8, c[i+1] at r12 + (i+2)*8
    movsd xmm1, [r12 + rcx*8]           # c[i-1]
    movsd xmm2, [r12 + rcx*8 + 8]       # c[i]
    movsd xmm3, [r12 + rcx*8 + 16]      # c[i+1]
    
    # cmin = min(c[i-1], c[i], c[i+1])
    minsd xmm1, xmm2
    minsd xmm1, xmm3
    movsd xmm4, xmm1    # xmm4 = cmin
    
    # Load p[i-1], p[i], p[i+1]
    # Cell j has offset 7*(j+1)*8 bytes from q
    mov rax, rcx
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 32]      # p[i-1]
    
    mov rax, rcx
    add rax, 1
    imul rax, 7
    movsd xmm2, [r13 + rax*8 + 32]      # p[i]
    
    mov rax, rcx
    add rax, 2
    imul rax, 7
    movsd xmm3, [r13 + rax*8 + 32]      # p[i+1]
    
    # pmin = min(p[i-1], p[i], p[i+1])
    minsd xmm1, xmm2
    minsd xmm1, xmm3
    movsd xmm5, xmm1    # xmm5 = pmin
    
    # Load u[i-1], u[i+1]  (u at offset 1*8 = 8 in each cell)
    mov rax, rcx
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 8]       # u[i-1]
    
    mov rax, rcx
    add rax, 2
    imul rax, 7
    movsd xmm2, [r13 + rax*8 + 8]       # u[i+1]
    
    # div = 0.5 * (u[i+1] - u[i-1])
    subsd xmm2, xmm1
    movsd xmm3, [rip + .half_const]
    mulsd xmm2, xmm3
    movsd xmm6, xmm2    # xmm6 = div
    
    # Load p[i-1], p[i+1] again for grad calculation
    mov rax, rcx
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 32]      # p[i-1]
    
    mov rax, rcx
    add rax, 2
    imul rax, 7
    movsd xmm2, [r13 + rax*8 + 32]      # p[i+1]
    
    # grad = |0.5 * (p[i+1] - p[i-1])|
    subsd xmm2, xmm1
    movsd xmm3, [rip + .half_const]
    mulsd xmm2, xmm3
    andpd xmm2, [rip + .abs_mask]       # Absolute value
    movsd xmm7, xmm2    # xmm7 = grad
    
    # Evaluate shock conditions
    # Condition 1: grad >= 0.5 * pmin
    movsd xmm1, xmm5
    movsd xmm2, [rip + .half_const]
    mulsd xmm1, xmm2    # xmm1 = 0.5 * pmin
    
    comisd xmm7, xmm1   # Compare grad with 0.5*pmin
    jb .shock_is_zero
    
    # Condition 2: -(0.1 * cmin) >= div
    movsd xmm1, [rip + .one_tenth]
    mulsd xmm1, xmm4    # xmm1 = 0.1 * cmin
    
    movsd xmm2, [rip + .neg_one]
    mulsd xmm1, xmm2    # xmm1 = -0.1 * cmin
    
    comisd xmm1, xmm6   # Compare -0.1*cmin with div
    jb .shock_is_zero
    
    # Both conditions true, shock[i] = 1
    mov qword [r14 + rcx*8], 1
    jmp .shock_continue
    
.shock_is_zero:
    mov qword [r14 + rcx*8], 0
    
.shock_continue:
    inc rcx
    jmp .compute_shock_loop
    
.compute_shock_done:
    
    # Deallocate c array and restore stack
    imul r11, 8         # r11 = (n+2)*8 bytes
    add rsp, r11
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.half_const: .double 0.5
.one_tenth: .double 0.1
.neg_one: .double -1.0
.abs_mask: .quad 0x7FFFFFFFFFFFFFFF
