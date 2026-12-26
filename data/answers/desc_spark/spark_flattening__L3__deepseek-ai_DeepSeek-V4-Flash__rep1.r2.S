/* spark_flattening.S */
.text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    xor    %eax, %eax             # i = 0
    mov    %rdi, %r10             # n
    test   %r10, %r10
    jle    .L_return

.L_loop:
    # Process cell i
    # Initialize min as 1.0
    movsd  .L_one(%rip), %xmm15
    
    # j = i-1
    lea    -1(%rax), %rcx
    call   .L_cell_value
    movsd  %xmm0, %xmm14
    
    # j = i
    mov    %rax, %rcx
    call   .L_cell_value
    minsd  %xmm14, %xmm0
    movsd  %xmm0, %xmm14
    
    # j = i+1
    lea    1(%rax), %rcx
    call   .L_cell_value
    minsd  %xmm14, %xmm0
    
    # store to flat[i]
    movsd  %xmm0, (%rdx,%rax,8)
    
    inc    %rax
    cmp    %r10, %rax
    jl     .L_loop

.L_return:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

# Helper: compute value for cell j (rcx = j)
# Returns in xmm0
.L_cell_value:
    # r11 = q + 56*(j+3)  = base of cell j
    lea    3(%rcx), %r11          # j+3
    imul   $56, %r11, %r11        # *56
    add    %rsi, %r11             # + q
    
    # Compute d = |p[j+1] - p[j-1]|
    # p[j-1] = q[56*(j+2)+32] = base - 56 + 32 = base - 24
    # p[j+1] = q[56*(j+4)+32] = base + 56 + 32 = base + 88
    movsd  -24(%r11), %xmm0       # p[j-1]
    movsd  88(%r11), %xmm1        # p[j+1]
    subsd  %xmm0, %xmm1
    andpd  .L_abs_mask(%rip), %xmm1
    movsd  %xmm1, %xmm13          # d
    
    # Compute beta = d / max(|p[j+2]-p[j-2]|, 1e-99)
    # p[j-2] = q[56*(j+1)+32] = base - 112 + 32 = base - 80
    # p[j+2] = q[56*(j+5)+32] = base + 112 + 32 = base + 144
    movsd  -80(%r11), %xmm0       # p[j-2]
    movsd  144(%r11), %xmm1       # p[j+2]
    subsd  %xmm0, %xmm1
    andpd  .L_abs_mask(%rip), %xmm1
    maxsd  .L_eps(%rip), %xmm1
    movapd %xmm13, %xmm0
    divsd  %xmm1, %xmm0           # beta
    movsd  %xmm0, %xmm12
    
    # Compute z = d / (gamma * p[j])
    # gamma[j] = q[56*(j+3)+40] = base + 40
    # p[j]     = q[56*(j+3)+32] = base + 32
    movsd  40(%r11), %xmm2        # gamma
    movsd  32(%r11), %xmm0        # p[j]
    mulsd  %xmm0, %xmm2           # gamma * p[j]
    movapd %xmm13, %xmm0
    divsd  %xmm2, %xmm0           # z
    movsd  %xmm0, %xmm11          # save z
    
    # Check velocity condition: vx[j+1] < vx[j-1] ?
    # vx[j-1] = q[56*(j+2)+8] = base - 56 + 8 = base - 48
    # vx[j+1] = q[56*(j+4)+8] = base + 56 + 8 = base + 64
    movsd  -48(%r11), %xmm3       # vx[j-1]
    movsd  64(%r11), %xmm4        # vx[j+1]
    ucomisd %xmm3, %xmm4
    jae    .L_v_ge
    
    # vx[j+1] < vx[j-1], compute:
    # term1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
    # denominator = 0.10
    movsd  .L_085(%rip), %xmm0
    subsd  %xmm12, %xmm0
    divsd  .L_010(%rip), %xmm0
    xorps  %xmm1, %xmm1
    maxsd  %xmm1, %xmm0
    movsd  .L_one(%rip), %xmm1
    minsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm14          # save term1
    
    # term2 = min((0.75 - z) / (0.75 - 0.25), 1)
    # denominator = 0.50
    movsd  .L_075(%rip), %xmm0
    subsd  %xmm11, %xmm0
    divsd  .L_050(%rip), %xmm0
    movsd  .L_one(%rip), %xmm1
    minsd  %xmm1, %xmm0           # cap at 1
    
    # result = max(term1, term2)
    maxsd  %xmm14, %xmm0
    ret

.L_v_ge:
    movsd  .L_one(%rip), %xmm0
    ret

.section .rodata
.L_abs_mask:  .quad 0x7fffffffffffffff
.L_eps:       .double 1e-99
.L_085:       .double 0.85
.L_075:       .double 0.75
.L_010:       .double 0.10
.L_050:       .double 0.50
.L_one:       .double 1.0
