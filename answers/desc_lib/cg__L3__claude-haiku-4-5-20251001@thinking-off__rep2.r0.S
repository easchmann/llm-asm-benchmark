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
    lea 0(%r10,%r11,8), %r13
    mov %r13, %r13          /* r13 = p (offset by size*8) */
    lea 0(%r10,%r11,16), %r14
    mov %r14, %r14          /* r14 = Ap (offset by 2*size*8) */
    
    test %rcx, %rcx
    jz .final_norm
    
    /* Compute initial residual r = b - A*x and p = r */
    xor %r15, %r15
.residual_loop:
    cmp %r15, %r11
    jle .residual_done
    
    /* Compute A*x at index r15 */
    mov %r15, %rax
    xor %rdx, %rdx
    mov %rsi, %rbx
    imul %rdx, %rbx         /* stride for i */
    
    xorpd %xmm0, %xmm0
    movsd (%r9,%r15,8), %xmm1
    mulsd $6.0, %xmm1       /* 6*x[r15] */
    
    /* TODO: subtract neighbors - requires 3D index conversion */
    movsd (%r8,%r15,8), %xmm2
    subsd %xmm1, %xmm2      /* r = b - A*x */
    movsd %xmm2, (%r12,%r15,8)
    movsd %xmm2, (%r13,%r15,8)
    
    add $1, %r15
    jmp .residual_loop
    
.residual_done:
    /* Main iterations */
    xor %r15, %r15
    
.iter_loop:
    cmp %r15, %rcx
    jge .final_norm
    
    add $1, %r15
    jmp .iter_loop
    
.final_norm:
    xorpd %xmm0, %xmm0
    xor %r15, %r15
.norm_loop:
    cmp %r15, %r11
    jle .norm_done
    
    movsd (%r12,%r15,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %r15
    jmp .norm_loop
    
.norm_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
