    .text
    .globl mm3
    .type mm3, @function
    .section .rodata
.LC_zero:
    .long 0
    .long 0
    .section .text

mm3:
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbp
    pushq %rbx

    /*
     * Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
     * Stack: [rsp+56]=A, [rsp+64]=B, [rsp+72]=F, [rsp+80]=C, [rsp+88]=D, [rsp+96]=G
     */

    /*
     * Product 1: E = A * B
     * E(ni,nj) = A(ni,nk) * B(nk,nj)
     */
    movq %rdi, %r10     /* p = ni */
    movq %rdx, %r11     /* r = nk */
    movq %rsi, %r12     /* q = nj */
    movq %r9,  %r13     /* X = E */
    movq 56(%rsp), %r14 /* Y = A */
    movq 64(%rsp), %r15 /* Z = B base */

    movq %r12, %r8
    andq $-4, %r8       /* r8 = q & -4, vector part count */

    testq %r10, %r10
    jz .Lend_p1
    xorl %ebx, %ebx     /* i = 0 */

.Lp1_loop_i:
    /* rdx = &E[i][0] */
    movq %rbx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r13,%rax), %rdx

    /* Zero E[i][0..q-1] */
    movq %r12, %rax
    testq %rax, %rax
    jz .Lp1_zdone
.Lp1_zero:
    movl $.LC_zero, 0(%rdx)
    addq $8, %rdx
    decq %rax
    jnz .Lp1_zero
.Lp1_zdone:

    testq %r11, %r11
    jz .Lp1_next_i

    /* rbp = &A[i][0] */
    movq %rbx, %rax
    imulq %r11, %rax
    salq $3, %rax
    leaq (%r14,%rax), %rbp

    /* r15 = current B row pointer, starts at B base */
    /* We already have r15 = B base. For each i, r15 should start at B base.
       But we are advancing r15 inside the k loop. We need to save the base.
       Let me reorganize: use r15 for the base, and use another register for the current row.
       Actually, I'll use r12 as the base for Z and r15 as the current row pointer.
       But r12 is q. Let me use a different approach.
       
       Actually, I'll save the Z base in r12 and use r15 as the current row pointer.
       Wait, r12 is q. I need to save q elsewhere.
       
       Let me reassign:
       r10 = p (rows of X)
       r11 = r (inner dim)
       r12 = q (cols of X)
       r13 = X base
       r14 = Y base
       r15 = Z base (saved)
       rbp = current Y row
       rdx = current X row
       rax = counter
       r8 = q & -4
       
       For the Z row pointer, I'll use r12 temporarily? No, r12 is q.
       
       Let me use a different strategy: I'll save the Z base in r15, and at the start of each i loop,
       set a register (say, r12) to r15 (Z base), then use r12 as the current Z row pointer.
       But r12 is q. I'll need to save q in another register.
       
       This is getting complicated. Let me just use the fact that I can reload the Z base each i iteration.
       
       Actually, the simplest fix: save the Z base in a register that I'm not using. I have r10, r11, r12, r13, r14, r15.
       r10=p, r11=r, r12=q, r13=X, r14=Y, r15=Z base.
       I need a register for the current Z row. I can use r15 for the current Z row, and reload it from the base each i iteration.
       But I need to know the base. So I'll save the base in r12? No, r12 is q.
       
       Let me just reload the Z base from the stack each i iteration. That's cleaner.
    */
    
    /* Actually, let me just save the Z base in r15, and use a local variable on the stack for the current Z row.
       Or better: I'll just reload r15 from the stack at the start of each i iteration. */
    
    movq 64(%rsp), %r15  /* r15 = B base, reload for each i */
    
    movq %r11, %rax     /* k counter */

.Lp1_kloop:
    movsd (%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0

    testq %r8, %r8
    je .Lp1_k_scalar

    xorl %ecx, %ecx
.Lp1_kvec:
    vmulpd (%r15,%rcx,8), %ymm0, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    addl $4, %ecx
    cmpq %r8, %rcx
    jb .Lp1_kvec

.Lp1_k_scalar:
    movq %r8, %rcx
    cmpq %r12, %rcx
    jge .Lp1_knext

.Lp1_kscalar_loop:
    vmulsd (%r15,%rcx,8), %xmm0, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)
    addq $1, %rcx
    cmpq %r12, %rcx
    jb .Lp1_kscalar_loop

.Lp1_knext:
    addq $8, %rbp
    movq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %r15
    decq %rax
    jnz .Lp1_kloop

.Lp1_next_i:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp1_loop_i

.Lend_p1:

    /*
     * Product 2: F = C * D
     * F(nj,nl) = C(nj,nm) * D(nm,nl)
     */
    movq %rsi, %r10     /* p = nj */
    movq %r8,  %r11     /* r = nm */
    movq %rcx, %r12     /* q = nl */
    movq 72(%rsp), %r13 /* X = F */
    movq 80(%rsp), %r14 /* Y = C */
    movq 88(%rsp), %r15 /* Z = D base */

    movq %r12, %r8
    andq $-4, %r8

    testq %r10, %r10
    jz .Lend_p2
    xorl %ebx, %ebx

.Lp2_loop_i:
    movq %rbx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r13,%rax), %rdx

    movq %r12, %rax
    testq %rax, %rax
    jz .Lp2_zdone
.Lp2_zero:
    movl $.LC_zero, 0(%rdx)
    addq $8, %rdx
    decq %rax
    jnz .Lp2_zero
.Lp2_zdone:

    testq %r11, %r11
    jz .Lp2_next_i

    movq %rbx, %rax
    imulq %r11, %rax
    salq $3, %rax
    leaq (%r14,%rax), %rbp

    movq 88(%rsp), %r15  /* r15 = D base, reload for each i */
    movq %r11, %rax

.Lp2_kloop:
    movsd (%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0

    testq %r8, %r8
    je .Lp2_k_scalar

    xorl %ecx, %ecx
.Lp2_kvec:
    vmulpd (%r15,%rcx,8), %ymm0, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    addl $4, %ecx
    cmpq %r8, %rcx
    jb .Lp2_kvec

.Lp2_k_scalar:
    movq %r8, %rcx
    cmpq %r12, %rcx
    jge .Lp2_knext

.Lp2_kscalar_loop:
    vmulsd (%r15,%rcx,8), %xmm0, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)
    addq $1, %rcx
    cmpq %r12, %rcx
    jb .Lp2_kscalar_loop

.Lp2_knext:
    addq $8, %rbp
    movq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %r15
    decq %rax
    jnz .Lp2_kloop

.Lp2_next_i:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp2_loop_i

.Lend_p2:

    /*
     * Product 3: G = E * F
     * G(ni,nl) = E(ni,nj) * F(nj,nl)
     */
    movq %rdi, %r10     /* p = ni */
    movq %rsi, %r11     /* r = nj */
    movq %rcx, %r12     /* q = nl */
    movq 96(%rsp), %r13 /* X = G */
    movq %r9,  %r14     /* Y = E */
    movq 72(%rsp), %r15 /* Z = F base */

    movq %r12, %r8
    andq $-4, %r8

    testq %r10, %r10
    jz .Lend_p3
    xorl %ebx, %ebx

.Lp3_loop_i:
    movq %rbx, %rax
    imulq %r12, %rax
    salq $3, %rax
    leaq (%r13,%rax), %rdx

    movq %r12, %rax
    testq %rax, %rax
    jz .Lp3_zdone
.Lp3_zero:
    movl $.LC_zero, 0(%rdx)
    addq $8, %rdx
    decq %rax
    jnz .Lp3_zero
.Lp3_zdone:

    testq %r11, %r11
    jz .Lp3_next_i

    movq %rbx, %rax
    imulq %r11, %rax
    salq $3, %rax
    leaq (%r14,%rax), %rbp

    movq 72(%rsp), %r15  /* r15 = F base, reload for each i */
    movq %r11, %rax

.Lp3_kloop:
    movsd (%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0

    testq %r8, %r8
    je .Lp3_k_scalar

    xorl %ecx, %ecx
.Lp3_kvec:
    vmulpd (%r15,%rcx,8), %ymm0, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    addl $4, %ecx
    cmpq %r8, %rcx
    jb .Lp3_kvec

.Lp3_k_scalar:
    movq %r8, %rcx
    cmpq %r12, %rcx
    jge .Lp3_knext

.Lp3_kscalar_loop:
    vmulsd (%r15,%rcx,8), %xmm0, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)
    addq $1, %rcx
    cmpq %r12, %rcx
    jb .Lp3_kscalar_loop

.Lp3_knext:
    addq $8, %rbp
    movq %r12, %rcx
    salq $3, %rcx
    addq %rcx, %r15
    decq %rax
    jnz .Lp3_kloop

.Lp3_next_i:
    addq $1, %rbx
    cmpq %rbx, %r10
    jb .Lp3_loop_i

.Lend_p3:

    vzeroupper
    popq %rbx
    popq %rbp
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    ret

    .size mm3, .-mm3
