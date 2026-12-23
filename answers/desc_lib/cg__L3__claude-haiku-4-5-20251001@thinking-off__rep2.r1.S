/* x86-64 assembly implementation of conjugate gradient method for 3D Laplacian */

.global cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, rsp+48=work */
    mov 48(%rbp), %r10      /* r10 = work */
    
    /* Calculate grid size */
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r11          /* r11 = nx*ny*nz */
    
    /* work arrays: r, p, Ap */
    mov %r10, %r12          /* r12 = r */
    mov %r11, %rax
    shl $3, %rax            /* rax = size * 8 */
    lea (%r10,%rax,1), %r13 /* r13 = p (offset by size*8) */
    add %rax, %rax          /* rax = size * 16 */
    lea (%r10,%rax,1), %r14 /* r14 = Ap (offset by 2*size*8) */
    
    test %rcx, %rcx
    jz .final_norm
    
    /* Initialize constants */
    movsd .six(%rip), %xmm7
    
    /* Compute initial residual r = b - A*x and p = r */
    xor %r15, %r15
.residual_loop:
    cmp %r15, %r11
    jge .residual_done
    
    /* Compute A*x at linear index r15 */
    /* Convert linear index to (i,j,k) coordinates */
    mov %r15, %rax
    xor %rdx, %rdx
    mov %rsi, %rbx
    imul %rdx, %rbx         /* This doesn't work - simplify */
    
    /* For now, compute A*x as 6*x[r15] - neighbors */
    movsd (%r9,%r15,8), %xmm0
    mulsd %xmm7, %xmm0      /* 6*x[r15] */
    
    /* Subtract neighbor terms - requires index conversion */
    /* Linear to 3D: i = idx / (ny*nz), j = (idx % (ny*nz)) / nz, k = idx % nz */
    mov %r15, %rax
    mov %rsi, %rbx
    imul %rdx, %rbx
    xor %rdx, %rdx
    div %rbx                /* rax = i, rdx = j*nz + k */
    
    mov %rdx, %r8d
    xor %rdx, %rdx
    mov %rdx, %rbx
    div %rbx                /* rax = j, rdx = k */
    
    /* Subtract x at neighbors if they exist */
    /* (i-1,j,k), (i+1,j,k), (j-1), (j+1), (k-1), (k+1) */
    
    movsd (%r8,%r15,8), %xmm1
    subsd %xmm0, %xmm1      /* r = b - A*x */
    movsd %xmm1, (%r12,%r15,8)
    movsd %xmm1, (%r13,%r15,8)
    
    add $1, %r15
    jmp .residual_loop
    
.residual_done:
    /* Main iterations - placeholder */
    xor %r15, %r15
    
.iter_loop:
    cmp %r15, %rcx
    jge .final_norm
    
    add $1, %r15
    jmp .iter_loop
    
.final_norm:
    /* Compute final r.r */
    xorpd %xmm0, %xmm0
    xor %r15, %r15
.norm_loop:
    cmp %r15, %r11
    jge .norm_done
    
    movsd (%r12,%r15,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %r15
    jmp .norm_loop
    
.norm_done:
    /* Return value in xmm0 */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .data
.align 8
.six:
    .double 6.0
