.section .text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp
    
    mov %rdi, %r12           # nx
    mov %rsi, %r13           # ny
    mov %rdx, %r14           # nz
    mov %rcx, %r15           # iters
    mov %r8, -8(%rbp)        # b
    mov %r9, -16(%rbp)       # x
    mov 48(%rbp), %r10       # work
    
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11           # n
    
    mov %r11, %rax
    shl $3, %rax
    mov %rax, -24(%rbp)      # p_off = n*8
    mov %rax, %rbx
    shl $1, %rbx
    mov %rbx, -32(%rbp)      # q_off = 2*n*8
    
    # Compute A(x) into q
    xor %rcx, %rcx
.axl:
    cmp %r11, %rcx
    jge .axd
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %rbx
    div %rbx
    mov %rax, %rsi
    mov %rdx, %rdi           # k
    
    mov %rsi, %rax
    xor %rdx, %rdx
    mov %r13, %rbx
    div %rbx                 # i in rax, j in rdx
    mov %rax, %rbx           # i
    mov %rdx, %rsi           # j
    
    mov -16(%rbp), %r8
    movsd (%r8, %rcx, 8), %xmm0
    mulsd coeff_six(%rip), %xmm0
    
    mov %rbx, %rax
    test %rax, %rax
    jz .axi1
    dec %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    subsd (%r8, %rax, 8), %xmm0
.axi1:
    mov %rbx, %rax
    inc %rax
    cmp %r12, %rax
    jge .axi2
    dec %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov %rbx, %rdx
    inc %rdx
    imul %r13, %rdx
    add %rsi, %rdx
    imul %r14, %rdx
    add %rdi, %rdx
    subsd (%r8, %rdx, 8), %xmm0
.axi2:
    mov %rsi, %rax
    test %rax, %rax
    jz .axj1
    dec %rax
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    imul %r14, %rdx
    add %rdi, %rdx
    subsd (%r8, %rdx, 8), %xmm0
.axj1:
    mov %rsi, %rax
    inc %rax
    cmp %r13, %rax
    jge .axj2
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    imul %r14, %rdx
    add %rdi, %rdx
    subsd (%r8, %rdx, 8), %xmm0
.axj2:
    mov %rdi, %rax
    test %rax, %rax
    jz .axk1
    dec %rax
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rsi, %rdx
    imul %r14, %rdx
    add %rax, %rdx
    subsd (%r8, %rdx, 8), %xmm0
.axk1:
    mov %rdi, %rax
    inc %rax
    cmp %r14, %rax
    jge .axs
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rsi, %rdx
    imul %r14, %rdx
    add %rax, %rdx
    subsd (%r8, %rdx, 8), %xmm0
.axs:
    mov -32(%rbp), %rax
    add %rcx, %rax
    shl $3, %rax
    movsd %xmm0, (%r10, %rax, 1)
    inc %rcx
    jmp .axl
    
.axd:
    # r = b - A(x)
    xor %rcx, %rcx
.ril:
    cmp %r11, %rcx
    jge .rid
    mov -8(%rbp), %rax
    movsd (%rax, %rcx, 8), %xmm0
    mov -32(%rbp), %rdx
    add %rcx, %rdx
    shl $3, %rdx
    subsd (%r10, %rdx, 1), %xmm0
    movsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .ril
    
.rid:
    # p = r
    mov -24(%rbp), %rax
    xor %rcx, %rcx
.pil:
    cmp %r11, %rcx
    jge .pid
    movsd (%r10, %rcx, 8), %xmm0
    mov %rax, %rdx
    add %rcx, %rdx
    shl $3, %rdx
    movsd %xmm0, (%r10, %rdx, 1)
    inc %rcx
    jmp .pil
    
.pid:
    # rr = r.r
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.rrl:
    cmp %r11, %rcx
    jge .rrd
    movsd (%r10, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .rrl
    
.rrd:
    movsd %xmm0, -40(%rbp)   # rr
    
    xor %r8, %r8             # iteration
.iml:
    cmp %r15, %r8
    jge .imd
    
    # q = A(p)
    xor %rcx, %rcx
.apl:
    cmp %r11, %rcx
    jge .apd
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %rbx
    div %rbx
    mov %rax, %rsi
    mov %rdx, %rdi
    
    mov %rsi, %rax
    xor %rdx, %rdx
    mov %r13, %rbx
    div %rbx
    mov %rax, %rbx
    mov %rdx, %rsi
    
    mov -24(%rbp), %r9
    add %rcx, %r9
    shl $3, %r9
    movsd (%r10, %r9, 1), %xmm0
    mulsd coeff_six(%rip), %xmm0
    
    mov %rbx, %rax
    test %rax, %rax
    jz .api1
    dec %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -24(%rbp), %r9
    add %rax, %r9
    shl $3, %r9
    subsd (%r10, %r9, 1), %xmm0
.api1:
    mov %rbx, %rax
    inc %rax
    cmp %r12, %rax
    jge .api2
    dec %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov %rbx, %rdx
    inc %rdx
    imul %r13, %rdx
    add %rsi, %rdx
    imul %r14, %rdx
    add %rdi, %rdx
    mov -24(%rbp), %r9
    add %rdx, %r9
    shl $3, %r9
    subsd (%r10, %r9, 1), %xmm0
.api2:
    mov %rsi, %rax
    test %rax, %rax
    jz .apj1
    dec %rax
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    imul %r14, %rdx
    add %rdi, %rdx
    mov -24(%rbp), %r9
    add %rdx, %r9
    shl $3, %r9
    subsd (%r10, %r9, 1), %xmm0
.apj1:
    mov %rsi, %rax
    inc %rax
    cmp %r13, %rax
    jge .apj2
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    imul %r14, %rdx
    add %rdi, %rdx
    mov -24(%rbp), %r9
    add %rdx, %r9
    shl $3, %r9
    subsd (%r10, %r9, 1), %xmm0
.apj2:
    mov %rdi, %rax
    test %rax, %rax
    jz .apk1
    dec %rax
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rsi, %rdx
    imul %r14, %rdx
    add %rax, %rdx
    mov -24(%rbp), %r9
    add %rdx, %r9
    shl $3, %r9
    subsd (%r10, %r9, 1), %xmm0
.apk1:
    mov %rdi, %rax
    inc %rax
    cmp %r14, %rax
    jge .aps
    mov %rbx, %rdx
    imul %r13, %rdx
    add %rsi, %rdx
    imul %r14, %rdx
    add %rax, %rdx
    mov -24(%rbp), %r9
    add %rdx, %r9
    shl $3, %r9
    subsd (%r10, %r9, 1), %xmm0
.aps:
    mov -32(%rbp), %rax
    add %rcx, %rax
    shl $3, %rax
    movsd %xmm0, (%r10, %rax, 1)
    inc %rcx
    jmp .apl
    
.apd:
    # pq = p.q
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.pql:
    cmp %r11, %rcx
    jge .pqd
    mov -24(%rbp), %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r10, %rax, 1), %xmm1
    mov -32(%rbp), %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r10, %rax, 1), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .pql
    
.pqd:
    # alpha = rr / pq
    movsd -40(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -48(%rbp)   # alpha
    
    # x += alpha*p
    xor %rcx, %rcx
.xul:
    cmp %r11, %rcx
    jge .xud
    mov -16(%rbp), %rax
    movsd (%rax, %rcx, 8), %xmm0
    mov -24(%rbp), %rdx
    add %rcx, %rdx
    shl $3, %rdx
    movsd (%r10, %rdx, 1), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .xul
    
.xud:
    # r -= alpha*q
    xor %rcx, %rcx
    movsd -48(%rbp), %xmm1
.rul:
    cmp %r11, %rcx
    jge .rud
    movsd (%r10, %rcx, 8), %xmm0
    mov -32(%rbp), %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r10, %rax, 1), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .rul
    
.rud:
    # rr_new = r.r
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.rnl:
    cmp %r11, %rcx
    jge .rnd
    movsd (%r10, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .rnl
    
.rnd:
    movsd %xmm0, -56(%rbp)   # rr_new
    
    # beta = rr_new / rr
    movsd -40(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   # beta
    
    # p = r + beta*p
    xor %rcx, %rcx
    movsd -64(%rbp), %xmm1
.pul:
    cmp %r11, %rcx
    jge .pud
    movsd (%r10, %rcx, 8), %xmm0
    mov -24(%rbp), %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r10, %rax, 1), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r10, %rax, 1)
    inc %rcx
    jmp .pul
    
.pud:
    # rr = rr_new
    movsd -56(%rbp), %xmm0
    movsd %xmm0, -40(%rbp)
    
    inc %r8
    jmp .iml
    
.imd:
    movsd -40(%rbp), %xmm0
    
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
coeff_six:
    .double 6.0
