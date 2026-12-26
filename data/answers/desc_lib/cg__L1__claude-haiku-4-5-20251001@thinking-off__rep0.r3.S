.section .text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    # Save callee-saved registers
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    
    # Arguments
    mov %rdi, %r12           # nx
    mov %rsi, %r13           # ny
    mov %rdx, %r14           # nz
    mov %rcx, %r15           # iters
    mov %r8, %rbx            # b
    mov %r9, -48(%rbp)       # x
    mov 16(%rbp), %r10       # work
    
    # Calculate n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11           # n
    
    # Storage offsets in work array (in elements, not bytes):
    # r: 0 to n-1
    # p: n to 2n-1
    # q: 2n to 3n-1
    mov %r11, -56(%rbp)      # n_elements
    mov %r11, %rax
    shl $1, %rax
    mov %rax, -64(%rbp)      # q offset in elements (2*n)
    
    # Compute A(x) into q (work + 2*n elements)
    xor %r8, %r8             # index
.axl:
    cmp %r11, %r8
    jge .axd
    
    # Convert linear index r8 to (i,j,k)
    mov %r8, %rax
    xor %rdx, %rdx
    mov %r14, %rcx
    div %rcx                 # rax=idx/nz, rdx=k
    mov %rdx, %rdi           # k
    
    xor %rdx, %rdx
    mov %r13, %rcx
    div %rcx                 # rax=i, rdx=j
    mov %rax, %r9            # i
    mov %rdx, %rsi           # j
    
    # Load x[i,j,k] * 6
    mov -48(%rbp), %rax
    movsd (%rax, %r8, 8), %xmm0
    mulsd coeff_six(%rip), %xmm0
    
    # Subtract neighbors
    # i-1
    mov %r9, %rax
    test %rax, %rax
    jz .axi1
    mov %r9, %rax
    dec %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -48(%rbp), %rcx
    subsd (%rcx, %rax, 8), %xmm0
.axi1:
    # i+1
    mov %r9, %rax
    inc %rax
    cmp %r12, %rax
    jge .axi2
    mov %r9, %rax
    inc %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -48(%rbp), %rcx
    subsd (%rcx, %rax, 8), %xmm0
.axi2:
    # j-1
    mov %rsi, %rax
    test %rax, %rax
    jz .axj1
    mov %r9, %rax
    imul %r13, %rax
    add %rsi, %rax
    dec %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -48(%rbp), %rcx
    subsd (%rcx, %rax, 8), %xmm0
.axj1:
    # j+1
    mov %rsi, %rax
    inc %rax
    cmp %r13, %rax
    jge .axj2
    mov %r9, %rax
    imul %r13, %rax
    add %rsi, %rax
    inc %rax
    imul %r14, %rax
    add %rdi, %rax
    mov -48(%rbp), %rcx
    subsd (%rcx, %rax, 8), %xmm0
.axj2:
    # k-1
    mov %rdi, %rax
    test %rax, %rax
    jz .axk1
    mov %r9, %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    dec %rax
    mov -48(%rbp), %rcx
    subsd (%rcx, %rax, 8), %xmm0
.axk1:
    # k+1
    mov %rdi, %rax
    inc %rax
    cmp %r14, %rax
    jge .axs
    mov %r9, %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %rdi, %rax
    inc %rax
    mov -48(%rbp), %rcx
    subsd (%rcx, %rax, 8), %xmm0
.axs:
    # Store in q at offset 2*n
    mov -64(%rbp), %rax
    add %r8, %rax
    movsd %xmm0, (%r10, %rax, 8)
    inc %r8
    jmp .axl
    
.axd:
    # r = b - A(x) (r is at offset 0 in work)
    xor %r8, %r8
.ril:
    cmp %r11, %r8
    jge .rid
    movsd (%rbx, %r8, 8), %xmm0
    mov -64(%rbp), %rax
    add %r8, %rax
    subsd (%r10, %rax, 8), %xmm0
    movsd %xmm0, (%r10, %r8, 8)
    inc %r8
    jmp .ril
    
.rid:
    # p = r (p is at offset n in work)
    xor %r8, %r8
.pil:
    cmp %r11, %r8
    jge .pid
    movsd (%r10, %r8, 8), %xmm0
    mov %r11, %rax
    add %r8, %rax
    movsd %xmm0, (%r10, %rax, 8)
    inc %r8
    jmp .pil
    
.pid:
    # rr = r.r
    xor %r8, %r8
    xorpd %xmm0, %xmm0
.rrl:
    cmp %r11, %r8
    jge .rrd
    movsd (%r10, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    jmp .rrl
    
.rrd:
    movsd %xmm0, -72(%rbp)   # rr
    
    xor %r8, %r8             # iteration counter
.iml:
    cmp %r15, %r8
    jge .imd
    
    # q = A(p)
    xor %r9, %r9             # index
.apl:
    cmp %r11, %r9
    jge .apd
    
    # Convert linear index r9 to (i,j,k)
    mov %r9, %rax
    xor %rdx, %rdx
    mov %r14, %rcx
    div %rcx
    mov %rdx, %rdi           # k
    
    xor %rdx, %rdx
    mov %r13, %rcx
    div %rcx
    mov %rax, %rbx
    mov %rdx, %rsi           # j
    
    # Load p[i,j,k] * 6
    mov %r11, %rax
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm0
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
    mov %r11, %rcx
    add %rax, %rcx
    subsd (%r10, %rcx, 8), %xmm0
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
    mov %r11, %rcx
    add %rax, %rcx
    subsd (%r10, %rcx, 8), %xmm0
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
    mov %r11, %rcx
    add %rax, %rcx
    subsd (%r10, %rcx, 8), %xmm0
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
    mov %r11, %rcx
    add %rax, %rcx
    subsd (%r10, %rcx, 8), %xmm0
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
    mov %r11, %rcx
    add %rax, %rcx
    subsd (%r10, %rcx, 8), %xmm0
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
    mov %r11, %rcx
    add %rax, %rcx
    subsd (%r10, %rcx, 8), %xmm0
.aps:
    # Store in q at offset 2*n
    mov -64(%rbp), %rax
    add %r9, %rax
    movsd %xmm0, (%r10, %rax, 8)
    inc %r9
    jmp .apl
    
.apd:
    # pq = p.q
    xor %r9, %r9
    xorpd %xmm0, %xmm0
.pql:
    cmp %r11, %r9
    jge .pqd
    mov %r11, %rax
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm1
    mov -64(%rbp), %rax
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r9
    jmp .pql
    
.pqd:
    # alpha = rr / pq
    movsd -72(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -80(%rbp)   # alpha
    
    # x += alpha*p
    xor %r9, %r9
.xul:
    cmp %r11, %r9
    jge .xud
    mov -48(%rbp), %rax
    movsd (%rax, %r9, 8), %xmm0
    mov %r11, %rdx
    add %r9, %rdx
    movsd (%r10, %rdx, 8), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax, %r9, 8)
    inc %r9
    jmp .xul
    
.xud:
    # r -= alpha*q
    xor %r9, %r9
    movsd -80(%rbp), %xmm1
.rul:
    cmp %r11, %r9
    jge .rud
    movsd (%r10, %r9, 8), %xmm0
    mov -64(%rbp), %rax
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r10, %r9, 8)
    inc %r9
    jmp .rul
    
.rud:
    # rr_new = r.r
    xor %r9, %r9
    xorpd %xmm0, %xmm0
.rnl:
    cmp %r11, %r9
    jge .rnd
    movsd (%r10, %r9, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %r9
    jmp .rnl
    
.rnd:
    movsd %xmm0, -88(%rbp)   # rr_new
    
    # beta = rr_new / rr
    movsd -72(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)   # beta
    
    # p = r + beta*p
    xor %r9, %r9
    movsd -96(%rbp), %xmm1
.pul:
    cmp %r11, %r9
    jge .pud
    movsd (%r10, %r9, 8), %xmm0
    mov %r11, %rax
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r10, %rax, 8)
    inc %r9
    jmp .pul
    
.pud:
    # rr = rr_new
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)
    
    inc %r8
    jmp .iml
    
.imd:
    movsd -72(%rbp), %xmm0
    
    # Restore callee-saved registers
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    mov -40(%rbp), %r15
    
    add $96, %rsp
    pop %rbp
    ret

.section .rodata
coeff_six:
    .double 6.0
