.globl syrk
.section .text

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save alpha and beta in xmm registers (already there)
    # rdi = n, rsi = m, rdx = C, rcx = A
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = m
    movq %rdx, %r14        # r14 = C
    movq %rcx, %r15        # r15 = A
    
    # rbx = m & -4  (floor to multiple of 4)
    movq %r13, %rbx
    andq $-4, %rbx
    
    # Loop over rows i from 0 to n-1
    xorq %rbp, %rbp        # rbp = i = 0
    
.Lrow_loop:
    cmpq %r12, %rbp
    jge .Ldone
    
    # r8 = row i of A (A + i*m*8)
    movq %rbp, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r8
    
    # r9 = C + i*n*8
    movq %rbp, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9
    
    # Loop over columns j from 0 to i
    xorq %r11, %r11        # r11 = j = 0
    
.Lcol_loop:
    cmpq %rbp, %r11
    jg .Lnext_row
    
    # r10 = row j of A (A + j*m*8)
    movq %r11, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r10
    
    # Dot product of rows i and j
    # vector part over k = 0..rbx-1 step 4
    vxorpd %ymm2, %ymm2, %ymm2
    xorq %rax, %rax        # k = 0
    
.Lvec_loop:
    cmpq %rbx, %rax
    jge .Lscalar_part
    
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    
    addq $4, %rax
    jmp .Lvec_loop
    
.Lscalar_part:
    # Reduce ymm2 to scalar (horizontal sum)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovq %xmm2, %rsi       # rsi = d (low 64-bit double)
    
    # Scalar tail for remaining k from rbx to m-1
    movq %rbx, %rax
.Lscalar_tail:
    cmpq %r13, %rax
    jge .Lupdate
    
    movsd (%r8,%rax,8), %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %rax
    jmp .Lscalar_tail
    
.Lupdate:
    # C[i][j] = beta*C[i][j] + alpha*d
    movsd (%r9,%r11,8), %xmm3
    mulsd %xmm1, %xmm3       # beta*C[i][j]
    mulsd %xmm0, %xmm2       # alpha*d
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%r11,8)
    
    incq %r11
    jmp .Lcol_loop
    
.Lnext_row:
    incq %rbp
    jmp .Lrow_loop
    
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
