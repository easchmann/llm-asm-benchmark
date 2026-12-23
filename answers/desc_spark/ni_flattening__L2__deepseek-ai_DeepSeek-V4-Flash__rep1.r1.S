    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # Arguments:
    # rdi = n (long)
    # rsi = q (const double*)
    # rdx = flat (double*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r15          # n
    mov %rsi, %r14          # q base
    mov %rdx, %r13          # flat base
    
    # Constants we need:
    # eta = 1e-99
    movsd .Leta(%rip), %xmm15   # eta
    
    # 0.85 in xmm14
    movsd .Lc085(%rip), %xmm14
    
    # 0.75 in xmm13
    movsd .Lc075(%rip), %xmm13
    
    # 0.25 in xmm12 (unused but kept for clarity)
    movsd .Lc025(%rip), %xmm12
    
    # 1.0 in xmm11
    movsd .Lone(%rip), %xmm11
    
    # 0.1 in xmm10  (1/(0.85-0.75))
    movsd .Lc01(%rip), %xmm10
    
    # 0.5 in xmm9   (1/(0.75-0.25))
    movsd .Lc05(%rip), %xmm9
    
    # 0.0 in xmm8
    xorps %xmm8, %xmm8
    
    xor %r12, %r12          # loop index i = 0

loop_start:
    cmp %r15, %r12
    jge loop_end
    
    # Compute cell offsets (each cell = 7 doubles)
    # Base offsets:
    # i-2: (i-2+2)*7 = i*7
    # i-1: (i-1+2)*7 = (i+1)*7
    # i  : (i+2)*7 = (i+2)*7
    # i+1: (i+3)*7 = (i+3)*7
    # i+2: (i+4)*7 = (i+4)*7
    
    mov %r12, %rax          # i
    imul $7, %rax, %rax     # rax = i*7  -> offset for cell i-2 (index 0)
    
    # Load p_{i-1} = q[7*(i+1) + 4] (pressure index 4)
    lea 7(%rax), %rcx       # (i+1)*7
    movsd 4*8(%r14,%rcx,8), %xmm0   # p_{i-1}
    
    # Load p_{i+1} = q[7*(i+3) + 4]
    lea 21(%rax), %rcx      # (i+3)*7
    movsd 4*8(%r14,%rcx,8), %xmm1   # p_{i+1}
    
    # Delta p = |p_{i+1} - p_{i-1}|
    subsd %xmm0, %xmm1
    andpd .Labsmask(%rip), %xmm1    # absolute
    movapd %xmm1, %xmm0             # xmm0 = Delta p
    
    # Load p_{i-2} = q[7*i + 4]
    movsd 4*8(%r14,%rax,8), %xmm2   # p_{i-2}
    
    # Load p_{i+2} = q[7*(i+4) + 4]
    lea 28(%rax), %rcx
    movsd 4*8(%r14,%rcx,8), %xmm3   # p_{i+2}
    
    subsd %xmm2, %xmm3
    andpd .Labsmask(%rip), %xmm3    # |p_{i+2} - p_{i-2}|
    
    # b_i = Delta p / max(eta, |...|)
    maxsd %xmm15, %xmm3
    divsd %xmm3, %xmm0              # xmm0 = b
    
    # Z_i = Delta p / (gamma_i * p_i)
    # gamma_i = q[7*(i+2) + 5]
    lea 14(%rax), %rcx
    movsd 5*8(%r14,%rcx,8), %xmm1   # gamma
    
    # p_i = q[7*(i+2) + 4]
    movsd 4*8(%r14,%rcx,8), %xmm2   # p_i
    
    mulsd %xmm1, %xmm2              # gamma*p_i
    movapd %xmm0, %xmm3             # copy b
    divsd %xmm2, %xmm3              # xmm3 = Z
    
    # a_i = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
    movapd %xmm14, %xmm4            # 0.85
    subsd %xmm0, %xmm4              # 0.85 - b
    mulsd %xmm10, %xmm4             # *10
    maxsd %xmm8, %xmm4              # clamp lower 0
    minsd %xmm11, %xmm4             # clamp upper 1
    movapd %xmm4, %xmm0             # xmm0 = a
    
    # Check u_{i+1} < u_i ?
    # u = x-velocity, index 1
    # u_i = q[7*(i+2) + 1]
    lea 14(%rax), %rcx
    movsd 1*8(%r14,%rcx,8), %xmm1   # u_i
    # u_{i+1} = q[7*(i+3) + 1]
    lea 21(%rax), %rcx
    movsd 1*8(%r14,%rcx,8), %xmm2   # u_{i+1}
    comisd %xmm1, %xmm2             # compare u_{i+1} to u_i
    jae not_less                    # if u_{i+1} >= u_i -> flat=1
    
    # else: f = max(a, min(1, (0.75 - Z) / 0.5))
    movapd %xmm13, %xmm1            # 0.75
    subsd %xmm3, %xmm1              # 0.75 - Z
    mulsd %xmm9, %xmm1              # *2
    maxsd %xmm8, %xmm1              # max(0, ...)
    minsd %xmm11, %xmm1             # min(1, ...)
    maxsd %xmm0, %xmm1              # max(a, ...)
    jmp store_result

not_less:
    movapd %xmm11, %xmm1            # 1.0

store_result:
    # store flat[i]
    movsd %xmm1, (%r13,%r12,8)
    
    inc %r12
    jmp loop_start
    
loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Leta:      .double 1e-99
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc025:     .double 0.25
.Lone:      .double 1.0
.Lc01:      .double 10.0
.Lc05:      .double 2.0
.Labsmask:  .quad 0x7fffffffffffffff

.size ni_flattening, .-ni_flattening
