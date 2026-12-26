.text
.globl ni_flattening
ni_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    # Pre-load frequently used constants
    movsd   .L1_0(%rip), %xmm14       # xmm14 = 1.0
    movsd   .L0_0(%rip), %xmm15       # xmm15 = 0.0
    
    xor     %r8, %r8                  # i = 0
    
.loop:
    cmp     %rdi, %r8                 # if i >= n
    jge     .done
    
    # Calculate base offset: 56*i (7 doubles per cell, 8 bytes per double)
    mov     %r8, %r9
    imul    $56, %r9
    
    # Load pressures (offset 4 in cell = 32 bytes from cell base)
    movsd   32(%rsi, %r9), %xmm0      # p_{i-2}
    movsd   88(%rsi, %r9), %xmm1      # p_{i-1}
    movsd   144(%rsi, %r9), %xmm2     # p_i
    movsd   200(%rsi, %r9), %xmm3     # p_{i+1}
    movsd   256(%rsi, %r9), %xmm4     # p_{i+2}
    
    # Load velocities and gamma
    movsd   120(%rsi, %r9), %xmm5     # u_i (offset 1 in cell i+2)
    movsd   176(%rsi, %r9), %xmm6     # u_{i+1} (offset 1 in cell i+3)
    movsd   152(%rsi, %r9), %xmm7     # gamma_i (offset 5 in cell i+2)
    
    # Calculate delta_p = |p_{i+1} - p_{i-1}|
    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    movapd  .Lsign_mask(%rip), %xmm9
    andpd   %xmm9, %xmm8
    
    # Calculate |p_{i+2} - p_{i-2}|
    movsd   %xmm4, %xmm10
    subsd   %xmm0, %xmm10
    andpd   %xmm9, %xmm10
    
    # b = delta_p / max(eta, |p_{i+2} - p_{i-2}|)
    movsd   .Leta(%rip), %xmm11
    maxsd   %xmm11, %xmm10
    movsd   %xmm8, %xmm11
    divsd   %xmm10, %xmm11
    
    # Z = delta_p / (gamma_i * p_i)
    movsd   %xmm7, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm8, %xmm13
    divsd   %xmm12, %xmm13
    
    # a = max(0, min(1, (0.85 - b) / 0.1))
    movsd   .L0_85(%rip), %xmm12
    subsd   %xmm11, %xmm12
    divsd   .L0_1(%rip), %xmm12
    minsd   %xmm14, %xmm12
    maxsd   %xmm15, %xmm12
    
    # Check if u_{i+1} < u_i
    comisd  %xmm5, %xmm6
    jae     .else_branch
    
    # if u_{i+1} < u_i: f = max(a, min(1, (0.75 - Z) / 0.5))
    movsd   .L0_75(%rip), %xmm0
    subsd   %xmm13, %xmm0
    divsd   .L0_5(%rip), %xmm0
    minsd   %xmm14, %xmm0
    maxsd   %xmm12, %xmm0
    jmp     .store_result
    
.else_branch:
    # f = 1.0
    movsd   %xmm14, %xmm0
    
.store_result:
    movsd   %xmm0, (%rdx, %r8, 8)
    inc     %r8
    jmp     .loop
    
.done:
    ret

.section .data
.p2align 4
.Lsign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.Leta:
    .double 1e-99
.L0_85:
    .double 0.85
.L0_75:
    .double 0.75
.L0_1:
    .double 0.1
.L0_5:
    .double 0.5
.L1_0:
    .double 1.0
.L0_0:
    .double 0.0
