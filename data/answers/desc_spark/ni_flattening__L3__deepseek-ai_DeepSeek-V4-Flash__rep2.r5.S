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
    
    xor    %eax, %eax
    mov    %rdi, %r10          # n
    test   %r10, %r10
    jle    .Ldone

.Lloop:
    imul   $7, %rax, %r11      # r11 = 7*i

    # Load x-velocities
    movsd  15*8(%rsi,%r11,8), %xmm0   # xvel_i
    movsd  22*8(%rsi,%r11,8), %xmm1   # xvel_i+1

    # If xvel[i+1] >= xvel[i] -> flat=1
    comisd %xmm1, %xmm0
    jbe    .Lflat_one

    # d = |p_{i+1} - p_{i-1}|
    movsd  25*8(%rsi,%r11,8), %xmm2   # p_i+1
    movsd  11*8(%rsi,%r11,8), %xmm3   # p_i-1
    movapd %xmm2, %xmm4
    subsd  %xmm3, %xmm4
    andpd  .Labs_mask(%rip), %xmm4

    # denom = |p_{i+2} - p_{i-2}|, but at least 1e-99
    movsd  32*8(%rsi,%r11,8), %xmm2   # p_i+2
    movsd  4*8(%rsi,%r11,8), %xmm3    # p_i-2
    movapd %xmm2, %xmm5
    subsd  %xmm3, %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  .Lmin_den(%rip), %xmm6
    maxsd  %xmm6, %xmm5

    # b = d / denom
    divsd  %xmm5, %xmm4          # b in xmm4

    # z = d / (gamma_i * p_i)
    movsd  18*8(%rsi,%r11,8), %xmm2   # p_i
    movsd  19*8(%rsi,%r11,8), %xmm3   # gamma_i
    mulsd  %xmm2, %xmm3
    divsd  %xmm3, %xmm4          # z in xmm4

    # term1 = clamp((0.85 - b)/0.10, 0, 1)
    movsd  .Lc85(%rip), %xmm5
    subsd  %xmm4, %xmm5
    movsd  .Lc10(%rip), %xmm6
    divsd  %xmm6, %xmm5
    xorps  %xmm6, %xmm6
    maxsd  %xmm6, %xmm5
    movsd  .Lc1(%rip), %xmm6
    minsd  %xmm6, %xmm5

    # term2 = min((0.75 - z)/0.50, 1)
    movsd  .Lc75(%rip), %xmm6
    subsd  %xmm4, %xmm6
    movsd  .Lc50(%rip), %xmm7
    divsd  %xmm7, %xmm6
    movsd  .Lc1(%rip), %xmm7
    minsd  %xmm7, %xmm6

    # result = min(max(term1, term2), 1)
    maxsd  %xmm6, %xmm5
    minsd  %xmm7, %xmm5
    jmp    .Lstore

.Lflat_one:
    movsd  .Lc1(%rip), %xmm5

.Lstore:
    movsd  %xmm5, (%rdx,%rax,8)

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
