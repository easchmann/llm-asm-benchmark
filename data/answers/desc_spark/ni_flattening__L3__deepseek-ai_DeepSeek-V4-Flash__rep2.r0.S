    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat
    #
    # q layout: 7 doubles per cell, cells -2 to n+1
    #   q[7*(i+2)+v] where v: 0=density, 1=x-vel, 2=y-vel, 3=z-vel,
    #                         4=pressure, 5=gamma, 6=internal energy
    #
    # flat[i] for cell i (0 <= i < n)
    
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    # Clear counter
    xor    %eax, %eax
    
    # Setup loop bounds
    mov    %rdi, %r10          # n in r10
    test   %r10, %r10
    jle    .Ldone              # if n <= 0, exit
    
    # Process each cell i from 0 to n-1
.Lloop:
    # Compute offset for cell i: 7*(i+2)
    lea    (%rax,%rax,2), %r11 # 3*i
    lea    (%r11,%r11,2), %r11 # 3*i*3 = 9*i (incorrect, fix)
    
    # Correct offset: 7*(i+2) = 7*i + 14
    imul   $7, %rax, %r11
    add    $14, %r11           # offset in doubles for cell i
    
    # We need cells: i-2, i-1, i, i+1, i+2
    # offsets: 7*(i-2+2)=7*i, 7*(i-1+2)=7*i+7, 7*(i+2)=7*i+14,
    #          7*(i+1+2)=7*i+21, 7*(i+2+2)=7*i+28
    
    # Load values:
    # Pressure of i-1: q[7*i + 7 + 4] = q[7*i + 11]
    # Pressure of i+1: q[7*i + 21 + 4] = q[7*i + 25]
    # Pressure of i-2: q[7*i + 0 + 4] = q[7*i + 4]
    # Pressure of i+2: q[7*i + 28 + 4] = q[7*i + 32]
    # Pressure of i:   q[7*i + 14 + 4] = q[7*i + 18]
    # Gamma of i:      q[7*i + 14 + 5] = q[7*i + 19]
    # x-vel of i:      q[7*i + 14 + 1] = q[7*i + 15]
    # x-vel of i+1:    q[7*i + 21 + 1] = q[7*i + 22]
    
    # Use xmm0-3 for pressure values
    movsd  7*8(%rsi,%r11,8), %xmm0   # q[7*i+15] = xvel_i (offset 15)
    movsd  14*8(%rsi,%r11,8), %xmm1  # q[7*i+22] = xvel_i+1 (offset 22)
    
    # Check condition: xvel[i+1] < xvel[i]
    comisd %xmm1, %xmm0          # compare xvel_i and xvel_i+1
    jbe    .Lflat_one           # if xvel_i+1 >= xvel_i, flat=1
    
    # Need to compute pressure differences
    # p_minus1 = q[7*i+11]
    # p_plus1  = q[7*i+25]
    # p_minus2 = q[7*i+4]
    # p_plus2  = q[7*i+32]
    # p_i      = q[7*i+18]
    # gamma_i  = q[7*i+19]
    
    movsd  -7*8(%rsi,%r11,8), %xmm2  # q[7*i+11] = p_minus1
    movsd  7*8(%rsi,%r11,8), %xmm3   # q[7*i+25] = p_plus1
    # d = |p_plus1 - p_minus1|
    movapd %xmm3, %xmm4
    subsd  %xmm2, %xmm4          # p_plus1 - p_minus1
    andpd  .Labs_mask(%rip), %xmm4 # absolute value
    
    # b = d / |p_plus2 - p_minus2|, but at least 1e-99
    movsd  -14*8(%rsi,%r11,8), %xmm2  # q[7*i+4] = p_minus2
    movsd  14*8(%rsi,%r11,8), %xmm3   # q[7*i+32] = p_plus2
    movapd %xmm3, %xmm5
    subsd  %xmm2, %xmm5          # p_plus2 - p_minus2
    andpd  .Labs_mask(%rip), %xmm5 # absolute value
    
    # Ensure denominator at least 1e-99
    movsd  .Lmin_den(%rip), %xmm6
    maxsd  %xmm6, %xmm5          # max(denominator, 1e-99)
    
    # b = d / denominator
    divsd  %xmm5, %xmm4          # b in xmm4
    
    # z = d / (gamma_i * p_i)
    movsd  4*8(%rsi,%r11,8), %xmm2   # q[7*i+18] = p_i
    movsd  5*8(%rsi,%r11,8), %xmm3   # q[7*i+19] = gamma_i
    mulsd  %xmm2, %xmm3          # gamma_i * p_i
    divsd  %xmm3, %xmm4          # z = d / (gamma*p_i) in xmm4
    
    # Compute (0.85 - b) / 0.10
    movsd  .Lc85(%rip), %xmm5
    subsd  %xmm4, %xmm5          # 0.85 - b
    movsd  .Lc10(%rip), %xmm6
    divsd  %xmm6, %xmm5          # (0.85-b)/0.10
    # Clamp to [0,1]
    xorps  %xmm6, %xmm6
    maxsd  %xmm6, %xmm5          # max(0, ...)
    movsd  .Lc1(%rip), %xmm6
    minsd  %xmm6, %xmm5          # min(1, ...)
    
    # Compute (0.75 - z) / 0.50 capped at 1
    movsd  .Lc75(%rip), %xmm6
    subsd  %xmm4, %xmm6          # 0.75 - z
    movsd  .Lc50(%rip), %xmm7
    divsd  %xmm7, %xmm6          # (0.75-z)/0.50
    # cap at 1
    movsd  .Lc1(%rip), %xmm7
    minsd  %xmm7, %xmm6          # min(1, ...)
    
    # Result = max(first, second), then cap at 1
    maxsd  %xmm6, %xmm5          # flat_value in xmm5
    minsd  %xmm7, %xmm5          # final cap at 1
    
    jmp    .Lstore
    
.Lflat_one:
    movsd  .Lc1(%rip), %xmm5    # flat = 1.0
    
.Lstore:
    # Store result in flat[i]
    movsd  %xmm5, (%rdx,%rax,8)
    
    # Increment i
    inc    %rax
    cmp    %r10, %rax
    jl     .Lloop
    
.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
    
    .section .rodata
    .align 8
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0
.Lmin_den:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc10:
    .double 0.10
.Lc75:
    .double 0.75
.Lc50:
    .double 0.50
.Lc1:
    .double 1.0
    
    .size ni_flattening, .-ni_flattening
