.globl cg

cg:
    pushq %rbp
    movq %rsp, %rbp
    subq $80, %rsp
    
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Local variables on stack (offsets from rbp):
     * -8: nx
     * -16: ny
     * -24: nz
     * -32: iters
     * -40: b pointer
     * -48: x pointer
     * -56: work pointer
     * -64: grid_size
     */
    
    movq %rdi, -8(%rbp)      /* nx */
    movq %rsi, -16(%rbp)     /* ny */
    movq %rdx, -24(%rbp)     /* nz */
    movq %rcx, -32(%rbp)     /* iters */
    movq %r8, -40(%rbp)      /* b */
    movq %r9, -48(%rbp)      /* x */
    movq 16(%rbp), %rax      /* work from stack */
    movq %rax, -56(%rbp)     /* work */
    
    /* Calculate grid size: nx * ny * nz */
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, -64(%rbp)     /* grid_size */
    movq %rax, %r12          /* r12 = grid_size */
    
    /* work layout:
     * [0..grid_size): r (residual)
     * [grid_size..2*grid_size): p (search direction)
     * [2*grid_size..3*grid_size): Ap (A times p)
     */
    
    movq -56(%rbp), %r13     /* r13 = work pointer base */
    
    /* Initialize: compute r = b - A*x */
    /* First compute A*x into Ap at work+2*grid_size */
    
    movq -48(%rbp), %rax     /* rax = x */
    movq -56(%rbp), %rbx     /* rbx = work */
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rbx
    addq %rcx, %rbx          /* rbx = work + 2*grid_size (in bytes) */
    
    call apply_laplacian     /* compute A*x into rbx */
    
    /* r = b - Ap */
    movq -40(%rbp), %rsi     /* rsi = b */
    movq %r13, %rdi          /* rdi = r array */
    movq -56(%rbp), %rbx
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rbx
    addq %rcx, %rbx          /* rbx = Ap */
    movq %r12, %r8           /* counter */
    
.Linit_residual:
    movsd (%rsi), %xmm0
    subsd (%rbx), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rbx
    addq $8, %rdi
    decq %r8
    jnz .Linit_residual
    
    /* p = r */
    movq %r13, %rsi          /* rsi = r */
    movq %r13, %rdi
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi          /* rdi = p */
    movq %r12, %r8
    
.Lcopy_r_to_p:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Lcopy_r_to_p
    
    /* Main CG iteration loop */
    movq -32(%rbp), %rcx     /* rcx = iters */
    testq %rcx, %rcx
    jz .Liter_done
    
.Liter_loop:
    /* Compute A*p into Ap */
    movq %r13, %rax
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rax          /* rax = p */
    movq %r13, %rbx
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rbx
    addq %rcx, %rbx          /* rbx = Ap */
    
    call apply_laplacian     /* compute A*p into rbx */
    
    /* Compute r.r */
    movq %r13, %rsi
    movq %r12, %r8
    pxor %xmm1, %xmm1
    
.Lcompute_rr:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    addq $8, %rsi
    decq %r8
    jnz .Lcompute_rr
    
    movsd %xmm1, %xmm8      /* xmm8 = r.r (old) */
    
    /* Compute p.(A*p) */
    movq %r13, %rsi
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rsi          /* rsi = p */
    movq %r13, %rdi
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi
    addq %rcx, %rdi          /* rdi = Ap */
    movq %r12, %r8
    pxor %xmm2, %xmm2
    
.Lcompute_pAp:
    movsd (%rsi), %xmm0
    mulsd (%rdi), %xmm0
    addsd %xmm0, %xmm2
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Lcompute_pAp
    
    /* alpha = r.r / p.(A*p) */
    movsd %xmm8, %xmm9
    divsd %xmm2, %xmm9
    
    /* x += alpha * p */
    movq -48(%rbp), %rsi     /* rsi = x */
    movq %r13, %rdi
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi          /* rdi = p */
    movq %r12, %r8
    
.Lupdate_x:
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Lupdate_x
    
    /* r -= alpha * (A*p) */
    movq %r13, %rsi          /* rsi = r */
    movq %r13, %rdi
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi
    addq %rcx, %rdi          /* rdi = Ap */
    movq %r12, %r8
    
.Lupdate_r:
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Lupdate_r
    
    /* Compute new r.r */
    movq %r13, %rsi
    movq %r12, %r8
    pxor %xmm3, %xmm3
    
.Lcompute_new_rr:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm3
    addq $8, %rsi
    decq %r8
    jnz .Lcompute_new_rr
    
    /* beta = new_r.r / old_r.r */
    movsd %xmm3, %xmm10
    divsd %xmm8, %xmm10
    
    /* p = r + beta * p */
    movq %r13, %rsi          /* rsi = r */
    movq %r13, %rdi
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi          /* rdi = p */
    movq %r12, %r8
    
.Lupdate_p:
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Lupdate_p
    
    movq -32(%rbp), %rcx
    decq %rcx
    movq %rcx, -32(%rbp)
    jnz .Liter_loop
    
.Liter_done:
    /* Compute final r.r and return it */
    movq %r13, %rsi
    movq %r12, %rcx
    pxor %xmm0, %xmm0
    
.Lfinal_rr:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rcx
    jnz .Lfinal_rr
    
    /* Clean up and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    ret

/* Helper function: apply_laplacian
 * On entry:
 *   rax = input array pointer
 *   rbx = output array pointer (A*input result)
 *   -8(rbp) = nx
 *   -16(rbp) = ny
 *   -24(rbp) = nz
 */
apply_laplacian:
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Save parameters */
    movq %rax, %r12          /* r12 = input */
    movq %rbx, %r13          /* r13 = output */
    movq -8(%rbp), %r14      /* r14 = nx (from caller's frame) */
    movq -16(%rbp), %r15     /* r15 = ny */
    movq -24(%rbp), %r10     /* r10 = nz */
    
    xorq %r11, %r11          /* i counter */
    
.Lax_loop_i:
    cmpq %r14, %r11
    jge .Lax_loop_i_end
    
    xorq %rbx, %rbx          /* j counter */
    
.Lax_loop_j:
    cmpq %r15, %rbx
    jge .Lax_loop_j_end
    
    xorq %rcx, %rcx          /* k counter */
    
.Lax_loop_k:
    cmpq %r10, %rcx
    jge .Lax_loop_k_end
    
    /* Compute linear index: (i*ny + j)*nz + k */
    movq %r11, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    imulq %r10, %rax
    addq %rcx, %rax
    
    /* Load center value and multiply by 6 */
    movsd (%r12,%rax,8), %xmm1
    movsd %xmm1, %xmm0
    mulsd const_6(%rip), %xmm0
    
    /* Subtract neighbors */
    /* i-1 neighbor */
    cmpq $0, %r11
    je .Lax_skip_im1
    movq %r11, %rdx
    decq %rdx
    imulq %r15, %rdx
    addq %rbx, %rdx
    imulq %r10, %rdx
    addq %rcx, %rdx
    movsd (%r12,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lax_skip_im1:
    
    /* i+1 neighbor */
    movq %r11, %rdx
    incq %rdx
    cmpq %r14, %rdx
    jge .Lax_skip_ip1
    movq %rdx, %rsi
    imulq %r15, %rsi
    addq %rbx, %rsi
    imulq %r10, %rsi
    addq %rcx, %rsi
    movsd (%r12,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
.Lax_skip_ip1:
    
    /* j-1 neighbor */
    cmpq $0, %rbx
    je .Lax_skip_jm1
    movq %r11, %rdx
    imulq %r15, %rdx
    movq %rbx, %rsi
    decq %rsi
    addq %rsi, %rdx
    imulq %r10, %rdx
    addq %rcx, %rdx
    movsd (%r12,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lax_skip_jm1:
    
    /* j+1 neighbor */
    movq %rbx, %rdx
    incq %rdx
    cmpq %r15, %rdx
    jge .Lax_skip_jp1
    movq %r11, %rsi
    imulq %r15, %rsi
    addq %rdx, %rsi
    imulq %r10, %rsi
    addq %rcx, %rsi
    movsd (%r12,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
.Lax_skip_jp1:
    
    /* k-1 neighbor */
    cmpq $0, %rcx
    je .Lax_skip_km1
    movq %r11, %rdx
    imulq %r15, %rdx
    addq %rbx, %rdx
    imulq %r10, %rdx
    movq %rcx, %rsi
    decq %rsi
    addq %rsi, %rdx
    movsd (%r12,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lax_skip_km1:
    
    /* k+1 neighbor */
    movq %rcx, %rdx
    incq %rdx
    cmpq %r10, %rdx
    jge .Lax_skip_kp1
    movq %r11, %rsi
    imulq %r15, %rsi
    addq %rbx, %rsi
    imulq %r10, %rsi
    addq %rdx, %rsi
    movsd (%r12,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
.Lax_skip_kp1:
    
    /* Store result */
    movq %r11, %rsi
    imulq %r15, %rsi
    addq %rbx, %rsi
    imulq %r10, %rsi
    addq %rcx, %rsi
    movsd %xmm0, (%r13,%rsi,8)
    
    incq %rcx
    jmp .Lax_loop_k
    
.Lax_loop_k_end:
    incq %rbx
    jmp .Lax_loop_j
    
.Lax_loop_j_end:
    incq %r11
    jmp .Lax_loop_i
    
.Lax_loop_i_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    ret

.section .data
.align 8
const_6: .double 6.0
