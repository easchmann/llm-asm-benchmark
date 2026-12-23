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
    sub $80, %rsp
    
    # Arguments
    mov %rdi, %r12           # nx
    mov %rsi, %r13           # ny
    mov %rdx, %r14           # nz
    mov %rcx, %r15           # iters
    mov %r8, %rbx            # b
    mov %r9, -8(%rbp)        # save x
    mov 16(%rbp), %r10       # work (return addr + saved rbp + saved regs = 16 bytes)
    
    # Calculate n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11           # n
    
    # Storage offsets in work array:
    # r: 0 to n-1
    # p: n to 2n-1
    # q: 2n to 3n-1
    mov %r11, %rax
    shl $3, %rax             # n*8 in bytes
    mov %rax, -16(%rbp)      # p_offset
    shl $1, %rax             # 2*n*8
    mov %rax, -24(%rbp)      # q_offset
    
    # Compute A(x) into q (work + 2n*8)
    xor %rcx, %rcx
.axl:
    cmp %r11, %rcx
    jge .axd
    
    # Convert linear index rcx to (i,j,k)
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %rsi
    div %rsi                 # rax=idx/nz, rdx=k
    mov %rdx, %rdi           # k
    
    xor %rdx, %rdx
    mov %r13, %rsi
    div %rsi                 # rax=i, rdx=j
    mov %rax, %r8            # i
    mov %rdx, %r9            # j
    
    # Load x[i,j,k] * 6
    mov -8(%rbp), %rax
    movsd (%rax, %rcx, 8), %xmm0
    mulsd coeff_six(%rip), %xmm0
    
    # Subtract neighbors
    # i-1
    mov %r8, %rax
    test %rax, %rax
    jz .axi1
    mov %r8, %rax
    dec %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -8(%rbp), %rsi
    subsd (%rsi, %rax, 8), %xmm0
.axi1:
    # i+1
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .axi2
    mov %r8, %rax
    inc %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -8(%rbp), %rsi
    subsd (%rsi, %rax, 8), %xmm0
.axi2:
    # j-1
    mov %r9, %rax
    test %rax, %rax
    jz .axj1
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    dec %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -8(%rbp), %rsi
    subsd (%rsi, %rax, 8), %xmm0
.axj1:
    # j+1
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .axj2
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    inc %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -8(%rbp), %rsi
    subsd (%rsi, %rax, 8), %xmm0
.axj2:
    # k-1
    mov %rdi, %rax
    test %rax, %rax
    jz .axk1
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rdi, %rax
    dec %rax
    mov -8(%rbp), %rsi
    subsd (%rsi, %rax, 8), %xmm0
.axk1:
    # k+1
    mov %rdi, %rax
    inc %rax
    cmp %r14, %rax
    jge .axs
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %rdi, %rax
    inc %rax
    mov -8(%rbp), %rsi
    subsd (%rsi, %rax, 8), %xmm0
.axs:
    # Store in q
    mov -24(%rbp), %rax
    add %rcx, %rax
    movsd %xmm0, (%r10, %rax, 1)
    inc %rcx
    jmp .axl
    
.axd:
    # r = b - A(x)
    xor %rcx, %rcx
.ril:
    cmp %r11, %rcx
    jge .rid
    movsd (%rbx, %rcx, 8), %xmm0
    mov -24(%rbp), %rax
    add %rcx, %rax
    subsd (%r10, %rax, 1), %xmm0
    movsd %xmm0, (%r10, %rcx, 8)
    inc %rcx
    jmp .ril
    
.rid:
    # p = r
    mov -16(%rbp), %rax
    xor %rcx, %rcx
.pil:
    cmp %r11, %rcx
    jge .pid
    movsd (%r10, %rcx, 8), %xmm0
    movsd %xmm0, (%r10, %rax, 1)
    add $8, %rax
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
    movsd %xmm0, -32(%rbp)   # rr
    
    xor %r8, %r8             # iteration
.iml:
    cmp %r15, %r8
    jge .imd
    
    # q = A(p)
    xor %rcx, %rcx
.apl:
    cmp %r11, %rcx
    jge .apd
    
    # Convert linear index rcx to (i,j,k)
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %rsi
    div %rsi
    mov %rdx, %rdi           # k
    
    xor %rdx, %rdx
    mov %r13, %rsi
    div %rsi
    mov %rax, %rbx
    mov %rdx, %rsi           # j
    
    # Load p[i,j,k] * 6
    mov -16(%rbp), %rax
    add %rcx, %rax
    movsd (%r10, %rax, 1), %xmm0
    mulsd coeff_six(%rip), %xmm0
    
    # Subtract neighbors
    # i-1
    mov %rbx, %rax
    test %rax, %rax
    jz .api1
    mov %rbx, %rax
    dec %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -16(%rbp), %r9
    add %rax, %r9
    subsd (%r10, %r9, 1), %xmm0
.api1:
    # i+1
    mov %rbx, %rax
    inc %rax
    cmp %r12, %rax
    jge .api2
    mov %rbx, %rax
    inc %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -16(%rbp), %r9
    add %rax, %r9
    subsd (%r10, %r9, 1), %xmm0
.api2:
    # j-1
    mov %rsi, %rax
    test %rax, %rax
    jz .apj1
    mov %rbx, %rax
    imul %r13, %rax
    add %rsi, %rax
    dec %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -16(%rbp), %r9
    add %rax, %r9
    subsd (%r10, %r9, 1), %xmm0
.apj1:
    # j+1
    mov %rsi, %rax
    inc %rax
    cmp %r13, %rax
    jge .apj2
    mov %rbx, %rax
    imul %r13, %rax
    add %rsi, %rax
    inc %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -16(%rbp), %r9
    add %rax, %r9
    subsd (%r10, %r9, 1), %xmm0
.apj2:
    # k-1
    mov %rdi, %rax
    test %rax, %rax
    jz .apk1
    mov %rbx, %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    dec %rax
    mov -16(%rbp), %r9
    add %rax, %r9
    subsd (%r10, %r9, 1), %xmm0
.apk1:
    # k+1
    mov %rdi, %rax
    inc %rax
    cmp %r14, %rax
    jge .aps
    mov %rbx, %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    inc %rax
    mov -16(%rbp), %r9
    add %rax, %r9
    subsd (%r10, %r9, 1), %xmm0
.aps:
    # Store in q
    mov -24(%rbp), %rax
    add %rcx, %rax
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
    mov -16(%rbp), %rax
    add %rcx, %rax
    movsd (%r10, %rax, 1), %xmm1
    mov -24(%rbp), %rax
    add %rcx, %rax
    movsd (%r10, %rax, 1), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .pql
    
.pqd:
    # alpha = rr / pq
    movsd -32(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -40(%rbp)   # alpha
    
    # x += alpha*p
    xor %rcx, %rcx
.xul:
    cmp %r11, %rcx
    jge .xud
    mov -8(%rbp), %rax
    movsd (%rax, %rcx, 8), %xmm0
    mov -16(%rbp), %rdx
    add %rcx, %rdx
    movsd (%r10, %rdx, 1), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .xul
    
.xud:
    # r -= alpha*q
    xor %rcx, %rcx
    movsd -40(%rbp), %xmm1
.rul:
    cmp %r11, %rcx
    jge .rud
    movsd (%r10, %rcx, 8), %xmm0
    mov -24(%rbp), %rax
    add %rcx, %rax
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
    movsd %xmm0, -48(%rbp)   # rr_new
    
    # beta = rr_new / rr
    movsd -32(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)   # beta
    
    # p = r + beta*p
    xor %rcx, %rcx
    movsd -56(%rbp), %xmm1
.pul:
    cmp %r11, %rcx
    jge .pud
    movsd (%r10, %rcx, 8), %xmm0
    mov -16(%rbp), %rax
    add %rcx, %rax
    movsd (%r10, %rax, 1), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r10, %rax, 1)
    inc %rcx
    jmp .pul
    
.pud:
    # rr = rr_new
    movsd -48(%rbp), %xmm0
    movsd %xmm0, -32(%rbp)
    
    inc %r8
    jmp .iml
    
.imd:
    movsd -32(%rbp), %xmm0
    
    add $80, %rsp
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
