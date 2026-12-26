.globl cg

cg:
    push rbp
    mov rbp, rsp
    sub rsp, 80
    
    /* Save callee-saved registers */
    push rbx
    push r12
    push r13
    push r14
    push r15
    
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
    
    mov qword ptr -8(rbp), rdi      /* nx */
    mov qword ptr -16(rbp), rsi     /* ny */
    mov qword ptr -24(rbp), rdx     /* nz */
    mov qword ptr -32(rbp), rcx     /* iters */
    mov qword ptr -40(rbp), r8      /* b */
    mov qword ptr -48(rbp), r9      /* x */
    mov rax, qword ptr 16(rbp)      /* work from stack */
    mov qword ptr -56(rbp), rax     /* work */
    
    /* Calculate grid size: nx * ny * nz */
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx
    mov qword ptr -64(rbp), rax     /* grid_size */
    mov r12, rax                    /* r12 = grid_size */
    
    /* work layout:
     * [0..grid_size): r (residual)
     * [grid_size..2*grid_size): p (search direction)
     * [2*grid_size..3*grid_size): Ap (A times p)
     */
    
    mov r13, qword ptr -56(rbp)     /* r13 = work pointer base */
    
    /* Initialize: compute r = b - A*x */
    /* First compute A*x into Ap at work+2*grid_size */
    
    mov rax, qword ptr -48(rbp)     /* rax = x */
    mov rbx, qword ptr -56(rbp)     /* rbx = work */
    mov rcx, r12
    shl rcx, 3
    add rbx, rcx
    add rbx, rcx                    /* rbx = work + 2*grid_size (in bytes) */
    
    call apply_laplacian            /* compute A*x into rbx */
    
    /* r = b - Ap */
    mov rsi, qword ptr -40(rbp)     /* rsi = b */
    mov rdi, r13                    /* rdi = r array */
    mov rbx, qword ptr -56(rbp)
    mov rcx, r12
    shl rcx, 3
    add rbx, rcx
    add rbx, rcx                    /* rbx = Ap */
    mov r8, r12                     /* counter */
    
.Linit_residual:
    movsd xmm0, (rsi)
    subsd xmm0, (rbx)
    movsd (rdi), xmm0
    add rsi, 8
    add rbx, 8
    add rdi, 8
    dec r8
    jnz .Linit_residual
    
    /* p = r */
    mov rsi, r13                    /* rsi = r */
    mov rdi, r13
    mov rcx, r12
    shl rcx, 3
    add rdi, rcx                    /* rdi = p */
    mov r8, r12
    
.Lcopy_r_to_p:
    movsd xmm0, (rsi)
    movsd (rdi), xmm0
    add rsi, 8
    add rdi, 8
    dec r8
    jnz .Lcopy_r_to_p
    
    /* Main CG iteration loop */
    mov rcx, qword ptr -32(rbp)     /* rcx = iters */
    test rcx, rcx
    jz .Liter_done
    
.Liter_loop:
    /* Compute A*p into Ap */
    mov rax, r13
    mov rcx, r12
    shl rcx, 3
    add rax, rcx                    /* rax = p */
    mov rbx, r13
    mov rcx, r12
    shl rcx, 3
    add rbx, rcx
    add rbx, rcx                    /* rbx = Ap */
    
    call apply_laplacian            /* compute A*p into rbx */
    
    /* Compute r.r */
    mov rsi, r13
    mov r8, r12
    pxor xmm1, xmm1
    
.Lcompute_rr:
    movsd xmm0, (rsi)
    mulsd xmm0, xmm0
    addsd xmm1, xmm0
    add rsi, 8
    dec r8
    jnz .Lcompute_rr
    
    movsd xmm8, xmm1                /* xmm8 = r.r (old) */
    
    /* Compute p.(A*p) */
    mov rsi, r13
    mov rcx, r12
    shl rcx, 3
    add rsi, rcx                    /* rsi = p */
    mov rdi, r13
    mov rcx, r12
    shl rcx, 3
    add rdi, rcx
    add rdi, rcx                    /* rdi = Ap */
    mov r8, r12
    pxor xmm2, xmm2
    
.Lcompute_pAp:
    movsd xmm0, (rsi)
    mulsd xmm0, (rdi)
    addsd xmm2, xmm0
    add rsi, 8
    add rdi, 8
    dec r8
    jnz .Lcompute_pAp
    
    /* alpha = r.r / p.(A*p) */
    movsd xmm9, xmm8
    divsd xmm9, xmm2
    
    /* x += alpha * p */
    mov rsi, qword ptr -48(rbp)     /* rsi = x */
    mov rdi, r13
    mov rcx, r12
    shl rcx, 3
    add rdi, rcx                    /* rdi = p */
    mov r8, r12
    
.Lupdate_x:
    movsd xmm0, (rsi)
    movsd xmm1, (rdi)
    mulsd xmm1, xmm9
    addsd xmm0, xmm1
    movsd (rsi), xmm0
    add rsi, 8
    add rdi, 8
    dec r8
    jnz .Lupdate_x
    
    /* r -= alpha * (A*p) */
    mov rsi, r13                    /* rsi = r */
    mov rdi, r13
    mov rcx, r12
    shl rcx, 3
    add rdi, rcx
    add rdi, rcx                    /* rdi = Ap */
    mov r8, r12
    
.Lupdate_r:
    movsd xmm0, (rsi)
    movsd xmm1, (rdi)
    mulsd xmm1, xmm9
    subsd xmm0, xmm1
    movsd (rsi), xmm0
    add rsi, 8
    add rdi, 8
    dec r8
    jnz .Lupdate_r
    
    /* Compute new r.r */
    mov rsi, r13
    mov r8, r12
    pxor xmm3, xmm3
    
.Lcompute_new_rr:
    movsd xmm0, (rsi)
    mulsd xmm0, xmm0
    addsd xmm3, xmm0
    add rsi, 8
    dec r8
    jnz .Lcompute_new_rr
    
    /* beta = new_r.r / old_r.r */
    movsd xmm10, xmm3
    divsd xmm10, xmm8
    
    /* p = r + beta * p */
    mov rsi, r13                    /* rsi = r */
    mov rdi, r13
    mov rcx, r12
    shl rcx, 3
    add rdi, rcx                    /* rdi = p */
    mov r8, r12
    
.Lupdate_p:
    movsd xmm0, (rsi)
    movsd xmm1, (rdi)
    mulsd xmm1, xmm10
    addsd xmm0, xmm1
    movsd (rdi), xmm0
    add rsi, 8
    add rdi, 8
    dec r8
    jnz .Lupdate_p
    
    dec rcx
    test rcx, rcx
    mov rcx, qword ptr -32(rbp)
    dec rcx
    mov qword ptr -32(rbp), rcx
    jnz .Liter_loop
    
.Liter_done:
    /* Compute final r.r and return it */
    mov rsi, r13
    mov rcx, r12
    pxor xmm0, xmm0
    
.Lfinal_rr:
    movsd xmm1, (rsi)
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    add rsi, 8
    dec rcx
    jnz .Lfinal_rr
    
    /* Clean up and return */
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret

/* Helper function: apply_laplacian
 * On entry:
 *   rax = input array pointer
 *   rbx = output array pointer (A*input result)
 *   -8(rbp) = nx
 *   -16(rbp) = ny
 *   -24(rbp) = nz
 *   -64(rbp) = grid_size
 */
apply_laplacian:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    /* Save parameters */
    mov r12, rax                    /* r12 = input */
    mov r13, rbx                    /* r13 = output */
    mov r14, qword ptr -8(rbp+32)   /* r14 = nx */
    mov r15, qword ptr -16(rbp+32)  /* r15 = ny */
    mov r10, qword ptr -24(rbp+32)  /* r10 = nz */
    
    xor r11, r11                    /* i counter */
    
.Lax_loop_i:
    cmp r11, r14
    jge .Lax_loop_i_end
    
    xor rbx, rbx                    /* j counter */
    
.Lax_loop_j:
    cmp rbx, r15
    jge .Lax_loop_j_end
    
    xor rcx, rcx                    /* k counter */
    
.Lax_loop_k:
    cmp rcx, r10
    jge .Lax_loop_k_end
    
    /* Compute linear index: (i*ny + j)*nz + k */
    mov rax, r11
    imul rax, r15
    add rax, rbx
    imul rax, r10
    add rax, rcx
    
    /* Load center value and multiply by 6 */
    movsd xmm1, (r12, rax, 8)
    movsd xmm0, xmm1
    mulsd xmm0, [rel const_6]
    
    /* Subtract neighbors */
    /* i-1 neighbor */
    cmp r11, 0
    je .Lax_skip_im1
    mov rdx, r11
    dec rdx
    imul rdx, r15
    add rdx, rbx
    imul rdx, r10
    add rdx, rcx
    movsd xmm1, (r12, rdx, 8)
    subsd xmm0, xmm1
.Lax_skip_im1:
    
    /* i+1 neighbor */
    mov rdx, r11
    inc rdx
    cmp rdx, r14
    jge .Lax_skip_ip1
    dec rdx
    inc rdx
    imul rdx, r15
    add rdx, rbx
    imul rdx, r10
    add rdx, rcx
    movsd xmm1, (r12, rdx, 8)
    subsd xmm0, xmm1
.Lax_skip_ip1:
    
    /* j-1 neighbor */
    cmp rbx, 0
    je .Lax_skip_jm1
    mov rdx, r11
    imul rdx, r15
    mov rsi, rbx
    dec rsi
    add rdx, rsi
    imul rdx, r10
    add rdx, rcx
    movsd xmm1, (r12, rdx, 8)
    subsd xmm0, xmm1
.Lax_skip_jm1:
    
    /* j+1 neighbor */
    mov rdx, rbx
    inc rdx
    cmp rdx, r15
    jge .Lax_skip_jp1
    mov rsi, r11
    imul rsi, r15
    add rsi, rdx
    imul rsi, r10
    add rsi, rcx
    movsd xmm1, (r12, rsi, 8)
    subsd xmm0, xmm1
.Lax_skip_jp1:
    
    /* k-1 neighbor */
    cmp rcx, 0
    je .Lax_skip_km1
    mov rdx, r11
    imul rdx, r15
    add rdx, rbx
    imul rdx, r10
    mov rsi, rcx
    dec rsi
    add rdx, rsi
    movsd xmm1, (r12, rdx, 8)
    subsd xmm0, xmm1
.Lax_skip_km1:
    
    /* k+1 neighbor */
    mov rdx, rcx
    inc rdx
    cmp rdx, r10
    jge .Lax_skip_kp1
    mov rsi, r11
    imul rsi, r15
    add rsi, rbx
    imul rsi, r10
    add rsi, rdx
    movsd xmm1, (r12, rsi, 8)
    subsd xmm0, xmm1
.Lax_skip_kp1:
    
    /* Store result */
    mov rsi, r11
    imul rsi, r15
    add rsi, rbx
    imul rsi, r10
    add rsi, rcx
    movsd (r13, rsi, 8), xmm0
    
    inc rcx
    jmp .Lax_loop_k
    
.Lax_loop_k_end:
    inc rbx
    jmp .Lax_loop_j
    
.Lax_loop_j_end:
    inc r11
    jmp .Lax_loop_i
    
.Lax_loop_i_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret

.section .data
.align 8
const_6: .double 6.0
