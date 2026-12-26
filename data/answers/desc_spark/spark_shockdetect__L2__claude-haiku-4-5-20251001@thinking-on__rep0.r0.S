.globl spark_shockdetect

spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rcx = shock
    
    cmp rdi, 1
    jl .done
    
    push rbx
    push r12
    sub rsp, 16
    
    # Store tiny at [rsp]
    movsd [rsp], xmm0
    
    xor r8, r8  # i = 0
    
.main_loop:
    cmp r8, rdi
    jge .loop_end
    
    # Calculate byte offset for cell i-1 (base = 56*i)
    mov rax, r8
    imul rax, 56
    
    # Load cell i-1
    movsd xmm1, [rsi + rax + 0]       # rho_{i-1}
    movsd xmm2, [rsi + rax + 8]       # u_{i-1}
    movsd xmm3, [rsi + rax + 32]      # p_{i-1}
    movsd xmm4, [rsi + rax + 40]      # gamma_{i-1}
    
    # Load cell i
    movsd xmm5, [rsi + rax + 56]      # rho_i
    movsd xmm6, [rsi + rax + 64]      # u_i
    movsd xmm7, [rsi + rax + 88]      # p_i
    movsd xmm8, [rsi + rax + 96]      # gamma_i
    
    # Load cell i+1
    movsd xmm9, [rsi + rax + 112]     # rho_{i+1}
    movsd xmm10, [rsi + rax + 120]    # u_{i+1}
    movsd xmm11, [rsi + rax + 144]    # p_{i+1}
    movsd xmm12, [rsi + rax + 152]    # gamma_{i+1}
    
    movsd xmm13, [rsp]  # tiny
    
    # c_{i-1}
    movsd xmm14, xmm1
    maxsd xmm14, xmm13
    movsd xmm15, xmm3
    mulsd xmm15, xmm4
    divsd xmm15, xmm14
    sqrtsd xmm15, xmm15
    movsd [rsp + 8], xmm15
    
    # c_i
    movsd xmm14, xmm5
    maxsd xmm14, xmm13
    movsd xmm0, xmm7
    mulsd xmm0, xmm8
    divsd xmm0, xmm14
    sqrtsd xmm0, xmm0
    # c_i in xmm0
    
    # c_{i+1}
    movsd xmm14, xmm9
    maxsd xmm14, xmm13
    movsd xmm15, xmm11
    mulsd xmm15, xmm12
    divsd xmm15, xmm14
    sqrtsd xmm15, xmm15
    # c_{i+1} in xmm15
    
    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd xmm14, xmm3
    minsd xmm14, xmm7
    minsd xmm14, xmm11
    # p_min in xmm14
    
    # c_min = min(c_{i-1}, c_i, c_{i+1})
    movsd xmm4, [rsp + 8]  # c_{i-1}
    minsd xmm4, xmm0
    minsd xmm4, xmm15
    # c_min in xmm4
    
    # D_i = (1/2)(u_{i+1} - u_{i-1})
    movsd xmm12, xmm10
    subsd xmm12, xmm2
    mov r12, 0x3FE0000000000000
    movq xmm13, r12
    mulsd xmm12, xmm13
    # D_i in xmm12
    
    # G_i = |(1/2)(p_{i+1} - p_{i-1})|
    movsd xmm11, xmm11
    subsd xmm11, xmm3
    mulsd xmm11, xmm13
    # Get absolute value
    movq r9, xmm11
    mov r10, 0x7FFFFFFFFFFFFFFF
    and r9, r10
    movq xmm11, r9
    # G_i in xmm11
    
    # Check: G_i >= 0.5 * p_min
    movsd xmm9, xmm14
    mulsd xmm9, xmm13
    comisd xmm11, xmm9
    jb .shock_zero
    
    # Check: D_i <= -0.1 * c_min
    mov r12, 0xBFB9999999999999
    movq xmm9, r12
    movsd xmm10, xmm4
    mulsd xmm10, xmm9
    comisd xmm12, xmm10
    ja .shock_zero
    
    # Both true
    mov qword [rcx + r8*8], 1
    jmp .next_iter
    
.shock_zero:
    mov qword [rcx + r8*8], 0
    
.next_iter:
    inc r8
    jmp .main_loop
    
.loop_end:
    add rsp, 16
    pop r12
    pop rbx
    
.done:
    ret
