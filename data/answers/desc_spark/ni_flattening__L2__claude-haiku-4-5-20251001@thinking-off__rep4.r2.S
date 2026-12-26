.globl ni_flattening
.section .rodata
.align 8
eta_val: .double 1e-99
c085: .double 0.85
c075: .double 0.75
c025: .double 0.25
c010: .double 0.10
c050: .double 0.50
c1: .double 1.0
c0: .double 0.0
sign_mask: .quad 0x7fffffffffffffff

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q
    mov %rdx, %r14            # r14 = flat
    xor %rbx, %rbx            # rbx = i (loop counter)
    
.loop:
    cmp %rbx, %r12
    jle .done
    
    # Base offset for cell i-2 (guard index i)
    mov %rbx, %rax
    imul $56, %rax            # 56 = 7*8, base offset for cell at guard index i
    
    # Load p[i-2], p[i-1], p[i], p[i+1], p[i+2]
    # p[i-2] at offset rax + 32
    movsd 32(%r13,%rax), %xmm0
    # p[i-1] at offset rax + 56 + 32 = rax + 88
    movsd 88(%r13,%rax), %xmm1
    # p[i] at offset rax + 112 + 32 = rax + 144
    movsd 144(%r13,%rax), %xmm2
    # p[i+1] at offset rax + 112 + 32 = rax + 144
    movsd 200(%r13,%rax), %xmm3
    # p[i+2] at offset rax + 168 + 32 = rax + 200
    movsd 256(%r13,%rax), %xmm4
    
    # Load u[i] and u[i+1]
    # u[i] at offset rax + 112 + 8 = rax + 120
    movsd 120(%r13,%rax), %xmm5
    # u[i+1] at offset rax + 112 + 56 + 8 = rax + 176
    movsd 176(%r13,%rax), %xmm6
    
    # Load gamma[i] at offset rax + 112 + 40 = rax + 152
    movsd 152(%r13,%rax), %xmm7
    
    # Delta p_i = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    andpd sign_mask(%rip), %xmm8  # xmm8 = Delta p_i
    
    # |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    andpd sign_mask(%rip), %xmm9  # xmm9 = |p[i+2] - p[i-2]|
    
    # b_i = Delta p_i / max(eta, |p[i+2] - p[i-2]|)
    movsd eta_val(%rip), %xmm10
    maxsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11        # xmm11 = b_i
    
    # Z_i = Delta p_i / (gamma_i * p[i])
    movsd %xmm7, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm8, %xmm12
    divsd %xmm10, %xmm12        # xmm12 = Z_i
    
    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movsd c085(%rip), %xmm10
    subsd %xmm11, %xmm10
    divsd c010(%rip), %xmm10
    minsd c1(%rip), %xmm10
    maxsd c0(%rip), %xmm10       # xmm10 = a_i
    
    # temp = min(1, (0.75 - Z_i) / 0.50)
    movsd c075(%rip), %xmm13
    subsd %xmm12, %xmm13
    divsd c050(%rip), %xmm13
    minsd c1(%rip), %xmm13       # xmm13 = temp
    
    # Check if u[i+1] < u[i]
    ucomisd %xmm5, %xmm6
    jae .flatten_one
    
    # f_i = max(a_i, temp)
    maxsd %xmm10, %xmm13
    jmp .store
    
.flatten_one:
    movsd c1(%rip), %xmm13
    
.store:
    movsd %xmm13, (%r14,%rbx,8)
    
    inc %rbx
    jmp .loop
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
