.data
.align 16
.Lab_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.text
.globl lu

lu:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = A
    mov %rdx, %r14          # r14 = ipiv
    
    xor %rax, %rax          # info = 0
    xor %rbx, %rbx          # k = 0
    
.Lk_loop:
    cmp %r12, %rbx
    jge .Lexit_k
    
    mov %rbx, %r15          # p = k
    lea 1(%rbx), %rcx       # i = k + 1
    
.Li_pivot:
    cmp %r12, %rcx
    jge .Lend_pivot
    
    mov %rcx, %r8
    imul %r12, %r8
    add %rbx, %r8
    movsd (%r13,%r8,8), %xmm0
    
    mov %r15, %r9
    imul %r12, %r9
    add %rbx, %r9
    movsd (%r13,%r9,8), %xmm1
    
    andpd .Lab_mask(%rip), %xmm0
    andpd .Lab_mask(%rip), %xmm1
    
    ucomisd %xmm1, %xmm0
    jbe .Lskip_p_update
    mov %rcx, %r15
    
.Lskip_p_update:
    inc %rcx
    jmp .Li_pivot
    
.Lend_pivot:
    mov %r15, (%r14,%rbx,8)
    
    mov %r15, %r8
    imul %r12, %r8
    add %rbx, %r8
    movsd (%r13,%r8,8), %xmm0
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lzero_pivot
    
    cmp %rbx, %r15
    je .Lno_swap
    
    xor %rcx, %rcx
.Lswap_loop:
    cmp %r12, %rcx
    jge .Lend_swap
    
    mov %rbx, %r8
    imul %r12, %r8
    add %rcx, %r8
    
    mov %r15, %r9
    imul %r12, %r9
    add %rcx, %r9
    
    movsd (%r13,%r8,8), %xmm2
    movsd (%r13,%r9,8), %xmm3
    movsd %xmm3, (%r13,%r8,8)
    movsd %xmm2, (%r13,%r9,8)
    
    inc %rcx
    jmp .Lswap_loop
    
.Lend_swap:
.Lno_swap:
    lea 1(%rbx), %rcx
    
.Ldiv_loop:
    cmp %r12, %rcx
    jge .Lend_div
    
    mov %rcx, %r8
    imul %r12, %r8
    add %rbx, %r8
    movsd (%r13,%r8,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%r8,8)
    
    inc %rcx
    jmp .Ldiv_loop
    
.Lend_div:
    jmp .Lelim_loops
    
.Lzero_pivot:
    test %rax, %rax
    jnz .Lelim_loops
    mov %rbx, %rax
    inc %rax
    
.Lelim_loops:
    lea 1(%rbx), %rcx
    
.Lelim_i:
    cmp %r12, %rcx
    jge .Lend_elim_i
    
    lea 1(%rbx), %r8
    
.Lelim_j:
    cmp %r12, %r8
    jge .Lend_elim_j
    
    mov %rcx, %r9
    imul %r12, %r9
    add %rbx, %r9
    movsd (%r13,%r9,8), %xmm0
    
    mov %rbx, %r10
    imul %r12, %r10
    add %r8, %r10
    movsd (%r13,%r10,8), %xmm1
    
    mov %rcx, %r11
    imul %r12, %r11
    add %r8, %r11
    movsd (%r13,%r11,8), %xmm2
    
    mulsd %xmm1, %xmm0
    subsd %xmm0, %xmm2
    movsd %xmm2, (%r13,%r11,8)
    
    inc %r8
    jmp .Lelim_j
    
.Lend_elim_j:
    inc %rcx
    jmp .Lelim_i
    
.Lend_elim_i:
    inc %rbx
    jmp .Lk_loop
    
.Lexit_k:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
