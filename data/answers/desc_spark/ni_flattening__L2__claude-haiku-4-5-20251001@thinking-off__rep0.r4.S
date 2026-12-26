.section .text
.globl ni_flattening

ni_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    test %rdi, %rdi
    jle .done
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    
    # Load constants
    movsd eta(%rip), %xmm15     # xmm15 = eta = 1e-99
    movsd const_085(%rip), %xmm14    # xmm14 = 0.85
    movsd const_075(%rip), %xmm13   # xmm13 = 0.75
    movsd const_01(%rip), %xmm12   # xmm12 = 0.1
    movsd const_025(%rip), %xmm11   # xmm11 = 0.25
    movsd const_05(%rip), %xmm10   # xmm10 = 0.5
    movsd const_1(%rip), %xmm8    # xmm8 = 1.0
    movsd abs_mask(%rip), %xmm7    # xmm7 = sign mask for abs
    
    pxor %xmm9, %xmm9        # xmm9 = 0.0
    
    xor %r15, %r15           # r15 = i = 0
    
.loop:
    cmp %r12, %r15
    jge .done
    
    # Calculate indices for cell i and its neighbors
    # Cell i is at q[7*(i+2) + offset]
    
    mov %r15, %rax
    add $2, %rax             # rax = i+2
    mov %rax, %rbx
    add $1, %rbx             # rbx = i+3 (for i+1)
    mov %rax, %rcx
    sub $1, %rcx             # rcx = i+1 (for i-1)
    
    mov %rax, %r8
    add $2, %r8              # r8 = i+4 (for i+2)
    mov %rax, %r9
    sub $2, %r9              # r9 = i (for i-2)
    
    # Offset 0 = density, 1 = vx, 2 = vy, 3 = vz, 4 = pressure, 5 = gamma, 6 = energy
    
    # Load pressures for Delta_p calculation
    mov %rcx, %rax
    imul $56, %rax           # 7*8 bytes per cell
    movsd 32(%r13,%rax), %xmm0  # p[i-1]
    
    mov %rbx, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm1  # p[i+1]
    
    mov %r8, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm2  # p[i+2]
    
    mov %r9, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm3  # p[i-2]
    
    # Calculate Delta_p = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm1
    andpd %xmm7, %xmm1       # abs
    movsd %xmm1, %xmm4       # xmm4 = Delta_p
    
    # Calculate |p[i+2] - p[i-2]|
    subsd %xmm3, %xmm2
    andpd %xmm7, %xmm2       # abs
    
    # Calculate max(eta, |p[i+2] - p[i-2]|)
    maxsd %xmm15, %xmm2      # xmm2 = denominator for b
    
    # Calculate b = Delta_p / denominator
    divsd %xmm2, %xmm4       # xmm4 = b
    movsd %xmm4, %xmm5       # xmm5 = b (save for later)
    
    # Load gamma[i] and p[i]
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    movsd 40(%r13,%rax), %xmm2  # gamma[i]
    movsd 32(%r13,%rax), %xmm3  # p[i]
    
    # Calculate Z = Delta_p / (gamma[i] * p[i])
    mulsd %xmm3, %xmm2
    movsd %xmm4, %xmm1       # xmm1 = Delta_p
    divsd %xmm2, %xmm1       # xmm1 = Z
    
    # Calculate a = max(0, min(1, (0.85 - b) / 0.1))
    movsd %xmm14, %xmm2      # xmm2 = 0.85
    subsd %xmm5, %xmm2       # xmm2 = 0.85 - b
    divsd %xmm12, %xmm2      # divide by 0.1
    minsd %xmm8, %xmm2       # min with 1.0
    maxsd %xmm9, %xmm2       # max with 0.0
    movsd %xmm2, %xmm6       # xmm6 = a
    
    # Load u[i] and u[i+1]
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm2   # u[i]
    
    mov %r15, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm3   # u[i+1]
    
    # Check if u[i+1] < u[i]
    comisd %xmm2, %xmm3
    jge .else_f
    
    # if u[i+1] < u[i]: f = max(a, min(1, (0.75 - Z) / 0.5))
    movsd %xmm13, %xmm2      # xmm2 = 0.75
    subsd %xmm1, %xmm2       # xmm2 = 0.75 - Z
    divsd %xmm10, %xmm2      # divide by 0.5
    minsd %xmm8, %xmm2       # min with 1.0
    maxsd %xmm6, %xmm2       # max with a
    movsd %xmm2, %xmm7       # xmm7 = f
    jmp .store_f
    
.else_f:
    # else: f = 1
    movsd %xmm8, %xmm7       # xmm7 = 1.0
    
.store_f:
    # Store flat[i] = f
    movsd %xmm7, (%r14,%r15,8)
    
    inc %r15
    jmp .loop
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
eta:
    .double 1e-99
const_085:
    .double 0.85
const_075:
    .double 0.75
const_01:
    .double 0.1
const_025:
    .double 0.25
const_05:
    .double 0.5
const_1:
    .double 1.0
abs_mask:
    .quad 0x7fffffffffffffff
