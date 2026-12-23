.globl cg
.p2align 4
cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    /* rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+80]=work */
    mov %rdi, %r12        /* nx */
    mov %rsi, %r13        /* ny */
    mov %rdx, %r14        /* nz */
    mov %rcx, %r15        /* iters */
    mov %r8, -8(%rbp)     /* b */
    mov %r9, -16(%rbp)    /* x */
    mov 80(%rbp), %rbx    /* work */
    
    /* n = nx*ny*nz */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -24(%rbp)   /* n */
    
    /* r=work, p=work+n*8, q=work+2n*8 */
    mov %rbx, -32(%rbp)   /* r */
    mov %rax, %rcx
    shl $3, %rcx          /* n*8 */
    lea (%rbx,%rcx,1), %rax
    mov %rax, -40(%rbp)   /* p */
    shl $1, %rcx          /* 2*n*8 */
    lea (%rbx,%rcx,1), %rax
    mov %rax, -48(%rbp)   /* q */
    
    /* apply(nx, ny, nz, x, q) */
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov -16(%rbp), %rcx
    mov -48(%rbp), %r8
    call apply_fn
    
    /* r[i]=b[i]-q[i], p[i]=r[i] */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L1:
    cmp %rcx, %rax
    jge .L2
    mov -8(%rbp), %r9
    movsd (%r9,%rax,8), %xmm0
    mov -48(%rbp), %r10
    subsd (%r10,%rax,8), %xmm0
    mov -32(%rbp), %r11
    movsd %xmm0, (%r11,%rax,8)
    mov -40(%rbp), %r11
    movsd %xmm0, (%r11,%rax,8)
    add $1, %rax
    jmp .L1
.L2:
    /* rr=dot(n,r,r) */
    mov -24(%rbp), %rcx
    mov -32(%rbp), %rsi
    mov -32(%rbp), %rdx
    call dot_fn
    movsd %xmm0, -56(%rbp)
    
    xor %r8, %r8
.L3:
    cmp %r15, %r8
    jge .L4
    
    /* apply(nx,ny,nz,p,q) */
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov -40(%rbp), %rcx
    mov -48(%rbp), %r9
    call apply_fn
    
    /* alpha=rr/dot(n,p,q) */
    mov -24(%rbp), %rcx
    mov -40(%rbp), %rsi
    mov -48(%rbp), %rdx
    call dot_fn
    movsd -56(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -64(%rbp)
    
    /* x+=alpha*p, r-=alpha*q */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L5:
    cmp %rcx, %rax
    jge .L6
    movsd -64(%rbp), %xmm0
    mov -40(%rbp), %r9
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    mov -16(%rbp), %r10
    addsd (%r10,%rax,8), %xmm1
    movsd %xmm1, (%r10,%rax,8)
    
    movsd -64(%rbp), %xmm0
    mov -48(%rbp), %r9
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    mov -32(%rbp), %r10
    movsd (%r10,%rax,8), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    add $1, %rax
    jmp .L5
.L6:
    /* rr_new=dot(n,r,r) */
    mov -24(%rbp), %rcx
    mov -32(%rbp), %rsi
    mov -32(%rbp), %rdx
    call dot_fn
    
    /* beta=rr_new/rr */
    movsd -56(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)
    movsd %xmm0, -56(%rbp)
    
    /* p=r+beta*p */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L7:
    cmp %rcx, %rax
    jge .L8
    movsd -72(%rbp), %xmm0
    mov -40(%rbp), %r9
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    mov -32(%rbp), %r10
    addsd (%r10,%rax,8), %xmm1
    movsd %xmm1, (%r9,%rax,8)
    add $1, %rax
    jmp .L7
.L8:
    add $1, %r8
    jmp .L3
.L4:
    movsd -56(%rbp), %xmm0
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

apply_fn:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    xor %r8, %r8
.Ai:
    cmp %r12, %r8
    jge .Aie
    xor %r9, %r9
.Aj:
    cmp %r13, %r9
    jge .Aje
    xor %r10, %r10
.Ak:
    cmp %r14, %r10
    jge .Ake
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    
    movsd (%r15,%rax,8), %xmm0
    mulsd .const6(%rip), %xmm0
    
    cmp $0, %r8
    je .Askip1
    mov %r13, %rcx
    imul %r14, %rcx
    mov %rax, %r11
    sub %rcx, %r11
    movsd (%r15,%r11,8), %xmm1
    subsd %xmm1, %xmm0
.Askip1:
    mov %r8, %r11
    add $1, %r11
    cmp %r12, %r11
    jge .Askip2
    mov %r13, %rcx
    imul %r14, %rcx
    mov %rax, %r11
    add %rcx, %r11
    movsd (%r15,%r11,8), %xmm1
    subsd %xmm1, %xmm0
.Askip2:
    cmp $0, %r9
    je .Askip3
    mov %rax, %r11
    sub %r14, %r11
    movsd (%r15,%r11,8), %xmm1
    subsd %xmm1, %xmm0
.Askip3:
    mov %r9, %r11
    add $1, %r11
    cmp %r13, %r11
    jge .Askip4
    mov %rax, %r11
    add %r14, %r11
    movsd (%r15,%r11,8), %xmm1
    subsd %xmm1, %xmm0
.Askip4:
    cmp $0, %r10
    je .Askip5
    mov %rax, %r11
    sub $1, %r11
    movsd (%r15,%r11,8), %xmm1
    subsd %xmm1, %xmm0
.Askip5:
    mov %r10, %r11
    add $1, %r11
    cmp %r14, %r11
    jge .Askip6
    mov %rax, %r11
    add $1, %r11
    movsd (%r15,%r11,8), %xmm1
    subsd %xmm1, %xmm0
.Askip6:
    movsd %xmm0, (%rbx,%rax,8)
    add $1, %r10
    jmp .Ak
.Ake:
    add $1, %r9
    jmp .Aj
.Aje:
    add $1, %r8
    jmp .Ai
.Aie:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

dot_fn:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.Dl:
    cmp %rcx, %rax
    jge .De
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    add $1, %rax
    jmp .Dl
.De:
    ret

.data
.const6: .double 6.0
