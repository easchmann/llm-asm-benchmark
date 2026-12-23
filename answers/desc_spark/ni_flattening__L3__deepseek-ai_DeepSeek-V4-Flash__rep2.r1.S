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
    # Compute base offset for cell i: 7*i (in doubles)
    imul   $7, %rax, %r11      # r11 = 7*i
    
    # We need offsets relative to r11 (in doubles):
    #   p_i-2  = q[7*i + 4]       -> +4
    #   p_i-1  = q[7*i + 11]      -> +11
    #   p_i    = q[7*i + 18]      -> +18
    #   p_i+1  = q[7*i + 25]      -> +25
    #   p_i+2  = q[7*i + 32]      -> +32
    #   gamma_i= q[7*i + 19]      -> +19
    #   xvel_i = q[7*i + 15]      -> +15
    #   xvel_i+1 = q[7*i + 22]    -> +22
    
    # Load x-velocities
    movsd  15*8(%rsi,%r11,8), %xmm0   # xvel_i
    movsd  22*8(%rsi,%r11,8), %xmm1   # xvel_i+1
    
    # Check condition: xvel[i+1] < xvel[i]
    comisd %xmm1, %xmm0          # compare xvel_i and xvel_i+1
    jbe    .Lflat_one           # if xvel_i+1 >= xvel_i, flat=1
    
    # Compute d = |p_plus1 - p_minus1|
    movsd  25*8(%rsi,%r11,8), %xmm2   # p_i+1
    movsd  11*8(%rsi,%r11,8), %xmm3   # p_i-1
    movapd %xmm2, %xmm4
    subsd  %xmm3, %xmm4          # p_i+1 - p_i-1
    andpd  .Labs_mask(%rip), %xmm4 # |d|
    
    # Compute denominator = |p_plus2 - p_minus2|
    movsd  32*8(%rsi,%r11,8), %xmm2   # p_i+2
    movsd  4*8(%rsi,%r11,8), %xmm3    # p_i-2
    movapd %xmm2, %xmm5
    subsd  %xmm3, %xmm5          # p_i+2 - p_i-2
    andpd  .Labs_mask(%rip), %xmm5 # |denom|
    
    # Ensure denominator >= 1e-99
    movsd  .Lmin_den(%rip), %xmm6
    maxsd  %xmm6, %xmm5
    
    # b = d / denominator
    divsd  %xmm5, %xmm4          # b in xmm4
    
    # Compute z = d / (gamma_i * p_i)
    movsd  18*8(%rsi,%r11,8), %xmm2   # p_i
    movsd  19*8(%rsi,%r11,8), %xmm3   # gamma_i
    mulsd  %xmm2, %xmm3          # gamma_i * p_i
    divsd  %xmm3, %xmm4          # z = d / (gamma*p_i) in xmm4
    
    # Compute first term: (0.85 - b) / 0.10 clamped to [0,1]
    movsd  .Lc85(%rip), %xmm5
    subsd  %xmm4, %xmm5          # 0.85 - b
    movsd  .Lc10(%rip), %xmm6
    divsd  %xmm6, %xmm5          # (0.85-b)/0.10
    xorps  %xmm6, %xmm6
    maxsd  %xmm6, %xmm5          # max(0, ...)
    movsd  .Lc1(%rip), %xmm6
    minsd  %xmm6, %xmm5          # min(1, ...)
    
    # Compute second term: (0.75 - z) / 0.50 capped at 1
    movsd  .Lc75(%rip), %xmm6
    subsd  %xmm4, %xmm6          # 0.75 - z
    movsd  .Lc50(%rip), %xmm7
    divsd  %xmm7, %xmm6          # (0.75-z)/0.50
    movsd  .Lc1(%rip), %xmm7
    minsd  %xmm7, %xmm6          # min(1, ...)
    
    # Result = max(first, second), then cap at 1
    maxsd  %xmm6, %xmm5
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
