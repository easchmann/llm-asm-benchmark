.section .rodata
.align 8
eta_val: .double 1e-99
alpha_085: .double 0.85
alpha_075: .double 0.75
alpha_025: .double 0.25
one_val: .double 1.0
zero_val: .double 0.0
abs_mask: .quad 0x7fffffffffffffff

.section .text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    
    cmp $1, %r12
    jl .Lexit
    
    xor %r15, %r15           # r15 = i
    
.Lloop_i:
    cmp %r15, %r12
    jge .Lexit
    
    # For cell i, compute base offset: 56*i + 112 (for cell i itself)
    # Actually, let's use a clearer approach:
    # Cell offset in q: q[7*(i+2)+v]
    # For i=0: q[7*2+v] = q[14+v]
    # Byte offset: 8*(14+v)
    
    mov %r15, %rax
    add $2, %rax             # rax = i+2
    imul $56, %rax           # rax = 56*(i+2)
    
    # Load pressures (field 4, byte offset 8*4=32 within cell)
    movsd 32(%r13,%rax,1), %xmm0      # p_i at 56*(i+2)+32
    
    # Load neighboring pressures
    # i-1: 56*(i+1)+32
    # i+1: 56*(i+3)+32
    # i-2: 56*i+32
    # i+2: 56*(i+4)+32
    
    movsd -56(%r13,%rax,1), %xmm1     # p_{i-1} at 56*(i+1)+32
    movsd 56(%r13,%rax,1), %xmm2      # p_{i+1} at 56*(i+3)+32
    movsd -112(%r13,%rax,1), %xmm3    # p_{i-2} at 56*i+32
    movsd 112(%r13,%rax,1), %xmm4     # p_{i+2} at 56*(i+4)+32
    
    # Load gamma_i (field 5, byte offset 8*5=40)
    movsd 40(%r13,%rax,1), %xmm5      # gamma_i at 56*(i+2)+40
    
    # Load u_i and u_{i+1} (field 1, byte offset 8*1=8)
    movsd 8(%r13,%rax,1), %xmm6       # u_i at 56*(i+2)+8
    movsd 56(%r13,%rax,1), %xmm7      # u_{i+1} at 56*(i+3)+8
    
    # Delta p_i = |p_{i+1} - p_{i-1}|
    movsd %xmm2, %xmm8
    subsd %xmm1, %xmm8
    andpd abs_mask(%rip), %xmm8
    
    # |p_{i+2} - p_{i-2}|
    movsd %xmm4, %xmm9
    subsd %xmm3, %xmm9
    andpd abs_mask(%rip), %xmm9
    
    # b_i = Delta_p_i / max(eta, |p_{i+2}-p_{i-2}|)
    movsd eta_val(%rip), %xmm10
    maxsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    
    # Z_i = Delta_p_i / (gamma_i * p_i)
    movsd %xmm0, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13
    
    # a_i = max(0, min(1, (0.85-b_i)/(0.85-0.75)))
    movsd alpha_085(%rip), %xmm14
    subsd %xmm11, %xmm14
    movsd alpha_085(%rip), %xmm9
    subsd alpha_075(%rip), %xmm9
    divsd %xmm9, %xmm14
    maxsd zero_val(%rip), %xmm14
    minsd one_val(%rip), %xmm14
    
    # Check u_{i+1} < u_i
    ucomisd %xmm6, %xmm7
    jae .Lno_compression
    
    # f_i = max(a_i, min(1, (0.75-Z_i)/(0.75-0.25)))
    movsd alpha_075(%rip), %xmm9
    subsd %xmm13, %xmm9
    movsd alpha_075(%rip), %xmm10
    subsd alpha_025(%rip), %xmm10
    divsd %xmm10, %xmm9
    minsd one_val(%rip), %xmm9
    maxsd %xmm14, %xmm9
    movsd %xmm9, %xmm0
    jmp .Lstore_result
    
.Lno_compression:
    movsd one_val(%rip), %xmm0
    
.Lstore_result:
    movsd %xmm0, (%r14,%r15,8)
    inc %r15
    jmp .Lloop_i
    
.Lexit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
