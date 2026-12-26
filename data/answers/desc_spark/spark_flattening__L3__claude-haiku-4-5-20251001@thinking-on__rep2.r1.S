.section .data
const_0: .double 0.0
const_1: .double 1.0
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_25: .double 0.25
const_1e_minus_99: .double 1e-99
const_0_1: .double 0.1
const_0_5: .double 0.5

.section .text
.globl spark_flattening

spark_flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    subq $16, %rsp
    
    xorq %r8, %r8  # i = 0
    
.Lcell_loop_i:
    cmpq %rdi, %r8
    jge .Lcell_loop_i_end
    
    # Initialize minimum to 1.0
    movsd const_1(%rip), %xmm0
    
    # Loop j_offset = -1, 0, 1
    movq $-1, %r9
    
.Lcell_loop_j:
    cmpq $2, %r9
    jge .Lcell_loop_j_end
    
    # j = i + j_offset
    movq %r8, %r10
    addq %r9, %r10
    
    # pressure[j-1]: cell (j-1), byte offset = 56*(j-1+3) + 32
    movq %r10, %r12
    subq $1, %r12
    addq $3, %r12
    imulq $56, %r12
    movsd 32(%rsi, %r12, 1), %xmm1
    
    # pressure[j+1]
    movq %r10, %r12
    addq $1, %r12
    addq $3, %r12
    imulq $56, %r12
    movsd 32(%rsi, %r12, 1), %xmm2
    
    # d = |pressure[j+1] - pressure[j-1]|
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm3
    pxor %xmm4, %xmm4
    subsd %xmm2, %xmm4  # xmm4 = -xmm2
    maxsd %xmm4, %xmm3  # xmm3 = max(xmm2, -xmm2) = |xmm2|
    movsd %xmm3, %xmm2
    
    # pressure[j-2]
    movq %r10, %r12
    subq $2, %r12
    addq $3, %r12
    imulq $56, %r12
    movsd 32(%rsi, %r12, 1), %xmm3
    
    # pressure[j+2]
    movq %r10, %r12
    addq $2, %r12
    addq $3, %r12
    imulq $56, %r12
    movsd 32(%rsi, %r12, 1), %xmm4
    
    # denominator = |pressure[j+2] - pressure[j-2]|
    subsd %xmm3, %xmm4
    movsd %xmm4, %xmm5
    pxor %xmm6, %xmm6
    subsd %xmm4, %xmm6
    maxsd %xmm6, %xmm5
    
    # denominator = max(|pressure[j+2] - pressure[j-2]|, 1e-99)
    movsd const_1e_minus_99(%rip), %xmm6
    maxsd %xmm6, %xmm5
    
    # beta = d / denominator
    movsd %xmm2, %xmm7
    divsd %xmm5, %xmm7
    
    # Get gamma[j] and pressure[j]: cell j
    movq %r10, %r12
    addq $3, %r12
    imulq $56, %r12
    
    movsd 40(%rsi, %r12, 1), %xmm8  # gamma[j]
    movsd 32(%rsi, %r12, 1), %xmm9  # pressure[j]
    
    # z = d / (gamma[j] * pressure[j])
    movsd %xmm8, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm2, %xmm11
    divsd %xmm10, %xmm11
    
    # vx[j-1]
    movq %r10, %r12
    subq $1, %r12
    addq $3, %r12
    imulq $56, %r12
    movsd 8(%rsi, %r12, 1), %xmm12
    
    # vx[j+1]
    movq %r10, %r12
    addq $1, %r12
    addq $3, %r12
    imulq $56, %r12
    movsd 8(%rsi, %r12, 1), %xmm13
    
    # Check if vx[j+1] < vx[j-1]
    comisd %xmm12, %xmm13
    jae .Lno_vel_dec
    
    # Velocity decreasing: compute max of two parts
    # Part 1: (0.85 - beta) / 0.1, clamped to [0, 1]
    movsd const_0_85(%rip), %xmm14
    subsd %xmm7, %xmm14
    movsd const_0_1(%rip), %xmm15
    divsd %xmm15, %xmm14
    
    pxor %xmm15, %xmm15
    maxsd %xmm15, %xmm14
    movsd const_1(%rip), %xmm15
    minsd %xmm15, %xmm14
    
    # Part 2: (0.75 - z) / 0.5, capped at 1
    movsd const_0_75(%rip), %xmm15
    subsd %xmm11, %xmm15
    movsd const_0_5(%rip), %xmm1
    divsd %xmm1, %xmm15
    
    movsd const_1(%rip), %xmm1
    minsd %xmm1, %xmm15
    
    # value = max(part1, part2)
    maxsd %xmm15, %xmm14
    movsd %xmm14, %xmm1
    jmp .Lval_done
    
.Lno_vel_dec:
    movsd const_1(%rip), %xmm1
    
.Lval_done:
    minsd %xmm1, %xmm0
    
    incq %r9
    jmp .Lcell_loop_j
    
.Lcell_loop_j_end:
    movsd %xmm0, (%rdx, %r8, 8)
    
    incq %r8
    jmp .Lcell_loop_i
    
.Lcell_loop_i_end:
    addq $16, %rsp
    popq %r12
    popq %rbp
    retq
