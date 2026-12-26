.section .rodata
.align 32
six: .double 6.0

.section .text
.align 16
.type .laplacian, @function
.laplacian:
    /* Inputs: rdi=src, rsi=dst, rdx=nx, rcx=ny, r8=nz */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdx        /* nx */
    mov rbp, rcx        /* ny */
    mov r12, r8         /* nz */

    /* stride_i = ny * nz */
    mov rax, rbp
    imul rax, r12
    mov r13, rax        /* stride_i */
    mov r14, r12        /* stride_j = nz */

    xor r15, r15        /* i = 0 */
.lap_i_loop:
    cmp r15, rbx
    jge .lap_i_end

    xor r12, r12        /* j = 0 */
.lap_j_loop:
    cmp r12, rbp
    jge .lap_j_end

    /* base = i*stride_i + j*stride_j */
    mov rax, r15
    imul rax, r13
    mov rdx, r12
    imul rdx, r14
    add rax, rdx        /* rax = base index */

    lea r10, [rdi + rax*8]  /* src base */
    lea r9,  [rsi + rax*8]  /* dst base */

    xor r11, r11        /* k = 0 */
.lap_k_loop:
    cmp r11, r14        /* compare k with nz (r14) */
    jge .lap_k_end

    movsd xmm0, [r10 + r11*8]
    mulsd xmm0, [six]   /* 6 * center */

    /* i-1 */
    test r15, r15
    jz .lap_no_im1
    movsd xmm1, [r10 + r11*8 - r13*8]
    subsd xmm0, xmm1
.lap_no_im1:

    /* i+1 */
    mov rax, rbx
    dec rax
    cmp r15, rax
    jge .lap_no_ip1
    movsd xmm1, [r10 + r11*8 + r13*8]
    subsd xmm0, xmm1
.lap_no_ip1:

    /* j-1 */
    test r12, r12
    jz .lap_no_jm1
    movsd xmm1, [r10 + r11*8 - r14*8]
    subsd xmm0, xmm1
.lap_no_jm1:

    /* j+1 */
    mov rax, rbp
    dec rax
    cmp r12, rax
    jge .lap_no_jp1
    movsd xmm1, [r10 + r11*8 + r14*8]
    subsd xmm0, xmm1
.lap_no_jp1:

    /* k-1 */
    test r11, r11
    jz .lap_no_km1
    movsd xmm1, [r10 + r11*8 - 8]
    subsd xmm0, xmm1
.lap_no_km1:

    /* k+1 */
    mov rax, r14
    dec rax
    cmp r11, rax
    jge .lap_no_kp1
    movsd xmm1, [r10 + r11*8 + 8]
    subsd xmm0, xmm1
.lap_no_kp1:

    movsd [r9 + r11*8], xmm0
    inc r11
    jmp .lap_k_loop

.lap_k_end:
    inc r12
    jmp .lap_j_loop

.lap_j_end:
    inc r15
    jmp .lap_i_loop

.lap_i_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.align 16
.type .vec_sub, @function
.vec_sub:
    /* rdi=dest, rsi=src1, rdx=src2, rcx=n */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    mov rbx, rcx
    xor r12, r12
    shr rbx, 2
    jz .vec_sub_scalar

.vec_sub_vec_loop:
    vmovapd ymm0, [rsi + r12*8]
    vmovapd ymm1, [rdx + r12*8]
    vsubpd ymm0, ymm0, ymm1
    vmovapd [rdi + r12*8], ymm0
    add r12, 4
    dec rbx
    jnz .vec_sub_vec_loop

.vec_sub_scalar:
    mov rbx, rcx
    and rbx, 3
    jz .vec_sub_end
    lea r13, [r12*8]
.vec_sub_scalar_loop:
    movsd xmm0, [rsi + r13]
    subsd xmm0, [rdx + r13]
    movsd [rdi + r13], xmm0
    add r13, 8
    dec rbx
    jnz .vec_sub_scalar_loop

.vec_sub_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.align 16
.type .vec_copy, @function
.vec_copy:
    /* rdi=dest, rsi=src, rdx=n */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdx
    xor r12, r12
    shr rbx, 2
    jz .vec_copy_scalar

.vec_copy_vec_loop:
    vmovapd ymm0, [rsi + r12*8]
    vmovapd [rdi + r12*8], ymm0
    add r12, 4
    dec rbx
    jnz .vec_copy_vec_loop

.vec_copy_scalar:
    mov rbx, rdx
    and rbx, 3
    jz .vec_copy_end
    lea r13, [r12*8]
.vec_copy_scalar_loop:
    movsd xmm0, [rsi + r13]
    movsd [rdi + r13], xmm0
    add r13, 8
    dec rbx
    jnz .vec_copy_scalar_loop

.vec_copy_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.align 16
.type .dot, @function
.dot:
    /* rdi=vec1, rsi=vec2, rdx=n -> returns sum in xmm0 */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    vxorpd ymm4, ymm4, ymm4
    mov rbx, rdx
    xor r12, r12
    shr rbx, 2
    jz .dot_scalar

.dot_vec_loop:
    vmovapd ymm0, [rdi + r12*8]
    vmovapd ymm1, [rsi + r12*8]
    vmulpd ymm0, ymm0, ymm1
    vaddpd ymm4, ymm4, ymm0
    add r12, 4
    dec rbx
    jnz .dot_vec_loop

.dot_scalar:
    vextractf128 xmm0, ymm4, 1
    vaddpd xmm4, xmm4, xmm0
    vhaddpd xmm4, xmm4, xmm4
    vhaddpd xmm4, xmm4, xmm4

    mov rbx, rdx
    and rbx, 3
    jz .dot_end
    lea r13, [r12*8]
.dot_scalar_loop:
    movsd xmm0, [rdi + r13]
    mulsd xmm0, [rsi + r13]
    addsd xmm4, xmm0
    add r13, 8
    dec rbx
    jnz .dot_scalar_loop

.dot_end:
    vmovapd xmm0, xmm4
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.align 16
.type .axpy, @function
.axpy:
    /* rdi=y, rsi=x, rdx=n, xmm0=alpha */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    vbroadcastsd ymm0, xmm0
    mov rbx, rdx
    xor r12, r12
    shr rbx, 2
    jz .axpy_scalar

.axpy_vec_loop:
    vmovapd ymm1, [rsi + r12*8]
    vmulpd ymm1, ymm1, ymm0
    vmovapd ymm2, [rdi + r12*8]
    vaddpd ymm2, ymm2, ymm1
    vmovapd [rdi + r12*8], ymm2
    add r12, 4
    dec rbx
    jnz .axpy_vec_loop

.axpy_scalar:
    mov rbx, rdx
    and rbx, 3
    jz .axpy_end
    lea r13, [r12*8]
.axpy_scalar_loop:
    movsd xmm1, [rsi + r13]
    mulsd xmm1, xmm0
    addsd xmm1, [rdi + r13]
    movsd [rdi + r13], xmm1
    add r13, 8
    dec rbx
    jnz .axpy_scalar_loop

.axpy_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.align 16
.type .vec_r_beta_p, @function
.vec_r_beta_p:
    /* rdi=p (dest and src2), rsi=r (src1), rdx=n, xmm0=beta */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    vbroadcastsd ymm0, xmm0
    mov rbx, rdx
    xor r12, r12
    shr rbx, 2
    jz .vec_rbp_scalar

.vec_rbp_vec_loop:
    vmovapd ymm1, [rsi + r12*8]   /* r */
    vmovapd ymm2, [rdi + r12*8]   /* p */
    vmulpd ymm2, ymm2, ymm0       /* beta * p */
    vaddpd ymm2, ymm2, ymm1       /* r + beta*p */
    vmovapd [rdi + r12*8], ymm2
    add r12, 4
    dec rbx
    jnz .vec_rbp_vec_loop

.vec_rbp_scalar:
    mov rbx, rdx
    and rbx, 3
    jz .vec_rbp_end
    lea r13, [r12*8]
.vec_rbp_scalar_loop:
    movsd xmm1, [rsi + r13]   /* r */
    movsd xmm2, [rdi + r13]   /* p */
    mulsd xmm2, xmm0          /* beta * p */
    addsd xmm2, xmm1          /* r + beta*p */
    movsd [rdi + r13], xmm2
    add r13, 8
    dec rbx
    jnz .vec_rbp_scalar_loop

.vec_rbp_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.align 16
.globl cg
.type cg, @function
cg:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40          /* stack slots for scalars */
    mov rbp, rsp         /* rbp points to scalar slots */
    /* offsets: [rbp] = rTr_old, [rbp+8] = pAp, [rbp+16] = alpha, [rbp+24] = rTr_new, [rbp+32] = beta */

    mov rbx, rdi        /* nx */
    mov rbp, rsi        /* ny */
    mov r12, rdx        /* nz */
    mov r13, rcx        /* iters */
    mov r14, r8         /* b */
    mov r15, r9         /* x */
    /* work is 7th argument: after 6 pushes (48) + sub 40 (88) + return address (8) = 96 */
    mov r10, [rsp + 96] /* work */

    /* n = nx*ny*nz */
    mov rax, rbx
    imul rax, rbp
    imul rax, r12
    mov r11, rax        /* n */

    /* pointers */
    mov r8,  r10                /* r = work */
    lea r9,  [r10 + rax*8]      /* p = work + n*8 */
    lea r10, [r10 + rax*16]     /* Ap = work + 2*n*8 */

    /* Initial residual: r = b - A*x */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r15        /* src = x */
    mov rsi, r10        /* dst = Ap */
    mov rdx, rbx
    mov rcx, rbp
    mov r8,  r12
    call .laplacian
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* r = b - Ap */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r8         /* dest = r */
    mov rsi, r14        /* src1 = b */
    mov rdx, r10        /* src2 = Ap */
    mov rcx, r11        /* n */
    call .vec_sub
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* p = r */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r9         /* dest = p */
    mov rsi, r8         /* src = r */
    mov rdx, r11        /* n */
    call .vec_copy
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* rTr = dot(r, r) */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r8
    mov rsi, r8
    mov rdx, r11
    call .dot
    movsd [rbp], xmm0   /* rTr_old */
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* Main iteration loop */
    test r13, r13
    jz .cg_end

.cg_loop:
    /* Ap = A * p */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r9         /* src = p */
    mov rsi, r10        /* dst = Ap */
    mov rdx, rbx
    mov rcx, rbp
    mov r8,  r12
    call .laplacian
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* pAp = dot(p, Ap) */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r9
    mov rsi, r10
    mov rdx, r11
    call .dot
    movsd [rbp+8], xmm0 /* pAp */
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* alpha = rTr_old / pAp */
    movsd xmm0, [rbp]
    divsd xmm0, [rbp+8]
    movsd [rbp+16], xmm0 /* alpha */

    /* x = x + alpha * p */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r15        /* x */
    mov rsi, r9         /* p */
    mov rdx, r11
    movsd xmm0, [rbp+16]
    call .axpy
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* r = r - alpha * Ap */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r8         /* r */
    mov rsi, r10        /* Ap */
    mov rdx, r11
    movsd xmm0, [rbp+16]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0    /* xmm1 = -alpha */
    movapd xmm0, xmm1
    call .axpy
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* rTr_new = dot(r, r) */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r8
    mov rsi, r8
    mov rdx, r11
    call .dot
    movsd [rbp+24], xmm0 /* rTr_new */
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* beta = rTr_new / rTr_old */
    movsd xmm0, [rbp+24]
    divsd xmm0, [rbp]
    movsd [rbp+32], xmm0 /* beta */

    /* p = r + beta * p */
    push r8
    push r9
    push r10
    push r11
    push r13
    mov rdi, r9         /* p */
    mov rsi, r8         /* r */
    mov rdx, r11
    movsd xmm0, [rbp+32]
    call .vec_r_beta_p
    pop r13
    pop r11
    pop r10
    pop r9
    pop r8

    /* rTr_old = rTr_new */
    movsd xmm0, [rbp+24]
    movsd [rbp], xmm0

    dec r13
    jnz .cg_loop

.cg_end:
    /* return rTr_old in xmm0 */
    movsd xmm0, [rbp]

    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size cg, .-cg
