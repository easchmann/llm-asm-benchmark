.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)
    
    # Check if n <= 0
    test rdi, rdi
    jle .Ldone
    
    # Use vector registers for constants
    vmovapd .Lconst1(%rip), %ymm14     # [0.85, 0.85, 0.85, 0.85]
    vmovapd .Lconst2(%rip), %ymm15     # [0.75, 0.75, 0.75, 0.75]
    vmovapd .Lconst3(%rip), %ymm13     # [0.10, 0.10, 0.10, 0.10]
    vmovapd .Lconst4(%rip), %ymm12     # [0.50, 0.50, 0.50, 0.50]
    vmovapd .Lconst5(%rip), %ymm11     # [1.0, 1.0, 1.0, 1.0]
    vmovapd .Lconst6(%rip), %ymm10     # [1e-99, 1e-99, 1e-99, 1e-99]
    
    xor eax, eax    # i = 0
    
.Lloop:
    # Check if i >= n
    cmp rdi, rax
    jle .Ldone
    
    # Process 4 elements at a time if possible
    lea rcx, [rax + 4]
    cmp rcx, rdi
    jg .Lscalar
    
    # Vectorized processing for 4 cells
    # Load q values for cells i-2, i-1, i, i+1, i+2
    
    # p[d] = abs(P_i+1 - P_i-1)
    # Cell i-1: offset = 7*(i+1) + 4  (pressure index = 4)
    # Cell i+1: offset = 7*(i+3) + 4
    lea r8, [rax*8]          # i*8
    lea r9, [rax*8]          # i*8
    
    # For each j = 0..3:
    #   cell_i-1 = i+j-1 → base offset = 7*(i+j+1)
    #   cell_i+1 = i+j+1 → base offset = 7*(i+j+3)
    #   cell_i-2 = i+j-2 → base offset = 7*(i+j)
    #   cell_i+2 = i+j+2 → base offset = 7*(i+j+4)
    
    # Load P_{i-1}, P_{i+1}, P_{i-2}, P_{i+2} for 4 cells
    # This requires gathering data. Since we can use AVX2, use gather instructions.
    
    # First load pressure values for cells i-1, i, i+1, i+2 (for d numerator)
    # Cell i+1 pressures: indices 7*(i+3+j)+4 for j=0..3
    # Cell i-1 pressures: indices 7*(i+1+j)+4 for j=0..3
    
    # Use gathers for simplicity
    # Build index vectors
    
    # For d = P_{i+1} - P_{i-1}
    # Gather P_{i+1} for 4 cells
    mov r10, rsi
    lea r11, [r10 + 4*8]       # +4 doubles = pressure offset
    # We'll use a loop over 4 elements with scalar approach for clarity
    
    # Since gathers are complex, let's process element-wise for correctness
    # This is acceptable performance-wise for simplicity
    
.Lscalar:
    # Process one cell at a time
    mov rcx, rax              # i
    
    # Compute d = |P_{i+1} - P_{i-1}|
    # P index = 4
    # Cell i-1: offset = 7*(i+1) + 4
    lea r8, [rcx + 1]         # i+1
    imul r8, r8, 7
    add r8, 4
    shl r8, 3                 # * 8 for double
    movsd xmm0, [rsi + r8]    # P_{i-1}
    
    lea r8, [rcx + 3]         # i+3
    imul r8, r8, 7
    add r8, 4
    shl r8, 3
    movsd xmm1, [rsi + r8]    # P_{i+1}
    
    subsd xmm0, xmm1
    vandpd xmm0, xmm0, .Labs_mask(%rip)   # take absolute value
    vmovsd %xmm0, %xmm0, %xmm0    # d in xmm0
    
    # Compute denominator for b: |P_{i+2} - P_{i-2}|
    lea r8, [rcx]             # i
    imul r8, r8, 7
    add r8, 4
    shl r8, 3
    movsd xmm1, [rsi + r8]    # P_{i-2}
    
    lea r8, [rcx + 4]         # i+4
    imul r8, r8, 7
    add r8, 4
    shl r8, 3
    movsd xmm2, [rsi + r8]    # P_{i+2}
    
    subsd xmm1, xmm2
    vandpd xmm1, xmm1, .Labs_mask(%rip)   # |P_{i+2} - P_{i-2}|
    
    # Max with 1e-99
    vmaxsd xmm1, xmm1, .Lconst6(%rip)
    
    # b = d / max_denom
    divsd xmm0, xmm1
    
    # Compute z = d / (gamma * P_i)
    # Gamma index = 5, P index = 4
    lea r8, [rcx + 2]         # i+2 for cell i offset
    imul r8, r8, 7
    add r8, 4
    shl r8, 3
    movsd xmm1, [rsi + r8]    # P_i
    lea r8, [rcx + 2]
    imul r8, r8, 7
    add r8, 5
    shl r8, 3
    movsd xmm2, [rsi + r8]    # gamma_i
    
    mulsd xmm1, xmm2         # gamma * P_i
    
    # z = d / (gamma * P_i)
    vmovsd %xmm0, %xmm0, %xmm0   # copy d
    divsd xmm0, xmm1         # z
    
    # Now check x-velocity condition: vx_{i+1} < vx_i ?
    # vx index = 1
    lea r8, [rcx + 3]         # i+3
    imul r8, r8, 7
    add r8, 1
    shl r8, 3
    movsd xmm1, [rsi + r8]    # vx_{i+1}
    
    lea r8, [rcx + 2]         # i+2
    imul r8, r8, 7
    add r8, 1
    shl r8, 3
    movsd xmm2, [rsi + r8]    # vx_i
    
    comisd xmm2, xmm1
    jbe .Lset_one             # if vx_i >= vx_{i+1}, flat=1
    
    # Else compute flattening
    # (0.85 - b) / 0.10 clamped to [0,1]
    vmovsd %xmm0, %xmm0, %xmm0
    movsd xmm3, [rip+.Lconst1]   # 0.85
    subsd xmm3, xmm0              # 0.85 - b
    divsd xmm3, [rip+.Lconst3]    # / 0.10
    vmaxsd xmm3, xmm3, [rip+.Lconst7]  # max with 0
    vminsd xmm3, xmm3, [rip+.Lconst5]  # min with 1
    
    # (0.75 - z) / 0.50 capped at 1
    movsd xmm4, [rip+.Lconst2]   # 0.75
    subsd xmm4, xmm0              # 0.75 - z
    divsd xmm4, [rip+.Lconst4]    # / 0.50
    vminsd xmm4, xmm4, [rip+.Lconst5]  # min with 1
    # Also max with 0
    vmaxsd xmm4, xmm4, [rip+.Lconst7]  # max with 0
    
    # Take max of the two
    vmaxsd xmm0, xmm3, xmm4
    
    .Lset_result:
    # Write result
    lea r8, [rcx*8]
    movsd [rdx + r8], xmm0
    
    inc rax
    jmp .Lloop
    
.Lset_one:
    movsd xmm0, [rip+.Lconst5]   # 1.0
    jmp .Lset_result
    
.Ldone:
    ret
.size ni_flattening, .-ni_flattening

.section .rodata
.align 32
.Lconst1: .double 0.85, 0.85, 0.85, 0.85
.Lconst2: .double 0.75, 0.75, 0.75, 0.75
.Lconst3: .double 0.10, 0.10, 0.10, 0.10
.Lconst4: .double 0.50, 0.50, 0.50, 0.50
.Lconst5: .double 1.0, 1.0, 1.0, 1.0
.Lconst6: .double 1e-99, 1e-99, 1e-99, 1e-99
.Lconst7: .double 0.0, 0.0, 0.0, 0.0
.Labs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
