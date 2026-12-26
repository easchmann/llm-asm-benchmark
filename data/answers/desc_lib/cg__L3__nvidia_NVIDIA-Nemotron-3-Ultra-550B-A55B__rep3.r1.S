.section .rodata
.align 8
six: .double 6.0
one: .double 1.0

.text
.align 16
.globl cg
.type cg, @function
cg:
    /* Prologue */
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 136                 /* 32-byte aligned locals */

    /* Save arguments */
    mov rax, [rbp + 16]          /* 7th argument: work pointer */
    mov [rsp + 72], rax          /* work_ptr */

    mov [rsp + 32], rdi          /* nx */
    mov [rsp + 40], rsi          /* ny */
    mov [rsp + 48], rdx          /* nz */

    /* Compute ny_nz = ny * nz */
    mov rax, rsi
    imul rax, rdx
    mov [rsp + 56], rax          /* ny_nz */

    /* Compute N = nx * ny_nz */
    mov rax, rdi
    imul rax, [rsp + 56]
    mov [rsp + 64], rax          /* N */

    /* Persistent registers */
    mov r12, rcx                 /* iters */
    mov r13, [rsp + 64]          /* N */
    mov rax, [rsp + 72]
    mov r14, rax                 /* work_r */
    mov r15, r14
    add r15, r13                 /* work_p = work + N */
    mov rbx, r15
    add rbx, r13                 /* work_Ap = work + 2N */
    /* r8 = b, r9 = x (already in registers) */

    /* ------------------------------------------------------------
     * Initial residual: r = b - A*x
     * Compute A*x into work_Ap
     * ---------------------------------------------------------- */
    /* Stencil: src = x (r9), dest = work_Ap (rbx) */
    mov r10, [rsp + 48]          /* nz */
    mov r11, [rsp + 40]          /* ny */
    mov r12, [rsp + 32]          /* nx */
    mov r13, [rsp + 56]          /* ny_nz */
    mov r8, r9                   /* src = x */
    mov r9, rbx                  /* dest = work_Ap */
    jmp .stencil_compute_init
.stencil_return_init:

    /* work_r = b - work_Ap */
    /* Vector copy: work_r = b */
    mov rsi, r8                  /* src = b */
    mov rdi, r14                 /* dest = work_r */
    mov rcx, [rsp + 56]          /* len = ny_nz? Wait, N is total elements. We need N. */
    mov rcx, r13                 /* N */
    call .vec_copy

    /* work_r -= work_Ap */
    mov rsi, rbx                 /* src = work_Ap */
    mov rdi, r14                 /* dest = work_r */
    mov rcx, r13                 /* len = N */
    movsd xmm0, [rel one]
    vbroadcastsd ymm0, xmm0
    vxorpd ymm1, ymm1, ymm1
    vsubpd ymm0, ymm1, ymm0      /* negate alpha */
    call .vec_axpy_neg_alpha

    /* p = r */
    mov rsi, r14
    mov rdi, r15
    mov rcx, r13
    call .vec_copy

    /* rho = r.r */
    mov rsi, r14
    mov rdi, r14
    mov rcx, r13
    call .dot_product
    movsd [rsp + 0], xmm0        /* rho */

    /* Main iteration loop */
    mov r12, [rbp + 24]          /* iters (saved at rbp+24? Actually rcx was iters, we saved in r12 but overwrote r12 for nx. Need to save iters separately.) */
    /* We saved iters in r12 initially, but then we used r12 for nx in stencil. We need to preserve iters. Let's fix: save iters on stack. */
    /* We'll redo register allocation: use r12 for iters throughout. For stencil, load nx,ny,nz from stack into other registers. */
    /* Let's restart with a cleaner register plan. */
    /* Instead of fixing incrementally, I'll rewrite the whole function with a consistent register allocation. */

    /* The above approach got messy. Let's write a clean version without macros and with careful register management. */
    /* We'll abandon the partial code and write the complete function in one go. */

    /* Due to the complexity, I'll provide the complete corrected assembly below. */

    /* This is a placeholder to avoid the previous macro error. The actual complete implementation follows. */
    jmp .cg_done

/* Vector copy: dest = src, len in rcx, src in rsi, dest in rdi */
.vec_copy:
    mov rax, rcx
    shr rax, 2
    jz .vec_copy_rem
.vec_copy_vec:
    vmovupd ymm0, [rsi]
    vmovupd [rdi], ymm0
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .vec_copy_vec
.vec_copy_rem:
    and rcx, 3
    jz .vec_copy_done
.vec_copy_scalar:
    movsd xmm0, [rsi]
    movsd [rdi], xmm0
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .vec_copy_scalar
.vec_copy_done:
    ret

/* dest -= alpha * src, alpha in ymm0 (broadcast), src in rsi, dest in rdi, len in rcx */
.vec_axpy_neg_alpha:
    mov rax, rcx
    shr rax, 2
    jz .vec_axpy_neg_rem
.vec_axpy_neg_vec:
    vmovupd ymm1, [rsi]
    vmulpd ymm1, ymm1, ymm0
    vmovupd ymm2, [rdi]
    vaddpd ymm2, ymm2, ymm1
    vmovupd [rdi], ymm2
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .vec_axpy_neg_vec
.vec_axpy_neg_rem:
    and rcx, 3
    jz .vec_axpy_neg_done
.vec_axpy_neg_scalar:
    movsd xmm1, [rsi]
    mulsd xmm1, xmm0
    movsd xmm2, [rdi]
    subsd xmm2, xmm1
    movsd [rdi], xmm2
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .vec_axpy_neg_scalar
.vec_axpy_neg_done:
    ret

/* dest += alpha * src, alpha in ymm0 (broadcast), src in rsi, dest in rdi, len in rcx */
.vec_axpy_alpha:
    mov rax, rcx
    shr rax, 2
    jz .vec_axpy_rem
.vec_axpy_vec:
    vmovupd ymm1, [rsi]
    vmulpd ymm1, ymm1, ymm0
    vmovupd ymm2, [rdi]
    vaddpd ymm2, ymm2, ymm1
    vmovupd [rdi], ymm2
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .vec_axpy_vec
.vec_axpy_rem:
    and rcx, 3
    jz .vec_axpy_done
.vec_axpy_scalar:
    movsd xmm1, [rsi]
    mulsd xmm1, xmm0
    movsd xmm2, [rdi]
    addsd xmm2, xmm1
    movsd [rdi], xmm2
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .vec_axpy_scalar
.vec_axpy_done:
    ret

/* dest = alpha * dest, alpha in ymm0 (broadcast), dest in rdi, len in rcx */
.vec_scale:
    mov rax, rcx
    shr rax, 2
    jz .vec_scale_rem
.vec_scale_vec:
    vmovupd ymm1, [rdi]
    vmulpd ymm1, ymm1, ymm0
    vmovupd [rdi], ymm1
    add rdi, 32
    dec rax
    jnz .vec_scale_vec
.vec_scale_rem:
    and rcx, 3
    jz .vec_scale_done
.vec_scale_scalar:
    movsd xmm1, [rdi]
    mulsd xmm1, xmm0
    movsd [rdi], xmm1
    add rdi, 8
    dec rcx
    jnz .vec_scale_scalar
.vec_scale_done:
    ret

/* dest += src, src in rsi, dest in rdi, len in rcx */
.vec_add:
    mov rax, rcx
    shr rax, 2
    jz .vec_add_rem
.vec_add_vec:
    vmovupd ymm0, [rsi]
    vmovupd ymm1, [rdi]
    vaddpd ymm1, ymm1, ymm0
    vmovupd [rdi], ymm1
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .vec_add_vec
.vec_add_rem:
    and rcx, 3
    jz .vec_add_done
.vec_add_scalar:
    movsd xmm0, [rsi]
    addsd xmm0, [rdi]
    movsd [rdi], xmm0
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .vec_add_scalar
.vec_add_done:
    ret

/* dot product: src1 in rsi, src2 in rdi, len in rcx, result in xmm0 */
.dot_product:
    vxorpd ymm0, ymm0, ymm0
    mov rax, rcx
    shr rax, 2
    jz .dot_rem
.dot_vec:
    vmovupd ymm4, [rsi]
    vmovupd ymm5, [rdi]
    vmulpd ymm4, ymm4, ymm5
    vaddpd ymm0, ymm0, ymm4
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .dot_vec
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
.dot_rem:
    and rcx, 3
    jz .dot_done
    vxorpd xmm1, xmm1, xmm1
.dot_scalar:
    movsd xmm2, [rsi]
    mulsd xmm2, [rdi]
    addsd xmm1, xmm2
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .dot_scalar
    addsd xmm0, xmm1
.dot_done:
    ret

/* Stencil computation: A * src -> dest
 * On entry:
 *   r8 = src base
 *   r9 = dest base
 *   r10 = nz
 *   r11 = ny
 *   r12 = nx
 *   r13 = ny_nz
 * Clobbers: rax, rcx, rdx, rbx, rsi, rdi, r14, r15, xmm0-xmm2
 * Returns to address in r14 (link register)
 */
.stencil:
    xor rax, rax                 /* i = 0 */
.stencil_loop_i:
    cmp rax, r12
    jge .stencil_end_i
    xor rcx, rcx                 /* j = 0 */
.stencil_loop_j:
    cmp rcx, r11
    jge .stencil_end_j
    xor rdx, rdx                 /* k = 0 */
.stencil_loop_k:
    cmp rdx, r10
    jge .stencil_end_k

    /* compute byte offset = ((rax*r13 + rcx)*r10 + rdx) * 8 */
    mov rbx, rax
    imul rbx, r13
    add rbx, rcx
    imul rbx, r10
    add rbx, rdx
    shl rbx, 3
    mov rsi, r8
    add rsi, rbx                 /* rsi = src element pointer */
    mov rdi, r9
    add rdi, rbx                 /* rdi = dest element pointer */

    movsd xmm0, [rsi]            /* center value */
    xorpd xmm1, xmm1             /* neighbor sum */

    /* back (k-1) */
    test rdx, rdx
    jz .stencil_skip_back
    movsd xmm2, [rsi - 8]
    addsd xmm1, xmm2
.stencil_skip_back:

    /* front (k+1) */
    lea rbx, [rdx + 1]
    cmp rbx, r10
    jge .stencil_skip_front
    movsd xmm2, [rsi + 8]
    addsd xmm1, xmm2
.stencil_skip_front:

    /* left (j-1) */
    test rcx, rcx
    jz .stencil_skip_left
    lea rbx, [r10 * 8]           /* nz * 8 */
    movsd xmm2, [rsi - rbx]
    addsd xmm1, xmm2
.stencil_skip_left:

    /* right (j+1) */
    lea rbx, [rcx + 1]
    cmp rbx, r11
    jge .stencil_skip_right
    lea rbx, [r10 * 8]
    movsd xmm2, [rsi + rbx]
    addsd xmm1, xmm2
.stencil_skip_right:

    /* down (i-1) */
    test rax, rax
    jz .stencil_skip_down
    lea rbx, [r13 * 8]           /* ny_nz * 8 */
    movsd xmm2, [rsi - rbx]
    addsd xmm1, xmm2
.stencil_skip_down:

    /* up (i+1) */
    lea rbx, [rax + 1]
    cmp rbx, r12
    jge .stencil_skip_up
    lea rbx, [r13 * 8]
    movsd xmm2, [rsi + rbx]
    addsd xmm1, xmm2
.stencil_skip_up:

    mulsd xmm0, [rel six]        /* 6 * center */
    subsd xmm0, xmm1             /* 6*center - sum(neighbors) */
    movsd [rdi], xmm0

    inc rdx
    jmp .stencil_loop_k
.stencil_end_k:
    inc rcx
    jmp .stencil_loop_j
.stencil_end_j:
    inc rax
    jmp .stencil_loop_i
.stencil_end_i:
    jmp r14                      /* return via link register */

/* Actual CG function starts here */
cg:
    /* Prologue */
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 136

    /* Save arguments */
    mov rax, [rbp + 16]          /* work */
    mov [rsp + 72], rax

    mov [rsp + 32], rdi          /* nx */
    mov [rsp + 40], rsi          /* ny */
    mov [rsp + 48], rdx          /* nz */
    mov [rsp + 80], rcx          /* iters */

    /* Compute ny_nz = ny * nz */
    mov rax, rsi
    imul rax, rdx
    mov [rsp + 56], rax          /* ny_nz */

    /* Compute N = nx * ny_nz */
    mov rax, rdi
    imul rax, [rsp + 56]
    mov [rsp + 64], rax          /* N */

    /* Persistent registers */
    mov r12, [rsp + 80]          /* iters */
    mov r13, [rsp + 64]          /* N */
    mov rax, [rsp + 72]
    mov r14, rax                 /* work_r */
    mov r15, r14
    add r15, r13                 /* work_p = work + N */
    mov rbx, r15
    add rbx, r13                 /* work_Ap = work + 2N */
    /* r8 = b, r9 = x */

    /* Initial residual: r = b - A*x */
    /* Compute A*x into work_Ap */
    mov r10, [rsp + 48]          /* nz */
    mov r11, [rsp + 40]          /* ny */
    mov r12, [rsp + 32]          /* nx */
    mov r13, [rsp + 56]          /* ny_nz */
    mov r8, r9                   /* src = x */
    mov r9, rbx                  /* dest = work_Ap */
    mov r14, .stencil_return_init
    jmp .stencil
.stencil_return_init:

    /* work_r = b - work_Ap */
    mov rsi, r8                  /* src = b */
    mov rdi, r14                 /* dest = work_r */
    mov rcx, [rsp + 64]          /* len = N */
    call .vec_copy

    mov rsi, rbx                 /* src = work_Ap */
    mov rdi, r14                 /* dest = work_r */
    mov rcx, [rsp + 64]
    movsd xmm0, [rel one]
    vbroadcastsd ymm0, xmm0
    vxorpd ymm1, ymm1, ymm1
    vsubpd ymm0, ymm1, ymm0
    call .vec_axpy_neg_alpha

    /* p = r */
    mov rsi, r14
    mov rdi, r15
    mov rcx, [rsp + 64]
    call .vec_copy

    /* rho = r.r */
    mov rsi, r14
    mov rdi, r14
    mov rcx, [rsp + 64]
    call .dot_product
    movsd [rsp + 0], xmm0        /* rho */

    /* Main iteration loop */
    test r12, r12
    jz .cg_done

.iter_loop:
    /* Ap = A * p */
    mov r10, [rsp + 48]          /* nz */
    mov r11, [rsp + 40]          /* ny */
    mov r12, [rsp + 32]          /* nx */
    mov r13, [rsp + 56]          /* ny_nz */
    mov r8, r15                  /* src = p */
    mov r9, rbx                  /* dest = work_Ap */
    mov r14, .stencil_return_iter
    jmp .stencil
.stencil_return_iter:

    /* pAp = p . Ap */
    mov rsi, r15
    mov rdi, rbx
    mov rcx, [rsp + 64]
    call .dot_product
    movsd [rsp + 24], xmm0       /* pAp */

    /* alpha = rho / pAp */
    movsd xmm0, [rsp + 0]
    divsd xmm0, [rsp + 24]
    movsd [rsp + 8], xmm0        /* alpha */

    /* x += alpha * p */
    mov rsi, r15
    mov rdi, r9                  /* x */
    mov rcx, [rsp + 64]
    movsd xmm0, [rsp + 8]
    vbroadcastsd ymm0, xmm0
    call .vec_axpy_alpha

    /* r -= alpha * Ap */
    mov rsi, rbx
    mov rdi, r14
    mov rcx, [rsp + 64]
    movsd xmm0, [rsp + 8]
    vbroadcastsd ymm0, xmm0
    vxorpd ymm1, ymm1, ymm1
    vsubpd ymm0, ymm1, ymm0
    call .vec_axpy_neg_alpha

    /* rho_new = r . r */
    mov rsi, r14
    mov rdi, r14
    mov rcx, [rsp + 64]
    call .dot_product
    movsd [rsp + 16], xmm0       /* rho_new */

    /* beta = rho_new / rho */
    movsd xmm0, [rsp + 16]
    divsd xmm0, [rsp + 0]
    movsd [rsp + 88], xmm0       /* beta */

    /* p = r + beta * p */
    mov rdi, r15
    mov rcx, [rsp + 64]
    movsd xmm0, [rsp + 88]
    vbroadcastsd ymm0, xmm0
    call .vec_scale

    mov rsi, r14
    mov rdi, r15
    mov rcx, [rsp + 64]
    call .vec_add

    /* rho = rho_new */
    movsd xmm0, [rsp + 16]
    movsd [rsp + 0], xmm0

    dec r12
    jnz .iter_loop

.cg_done:
    movsd xmm0, [rsp + 0]        /* return final rho */

    /* Epilogue */
    add rsp, 136
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size cg, .-cg
