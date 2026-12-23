.section .rodata
.align 8
six: .double 6.0
one: .double 1.0

.text
.align 16

/* vec_copy: dest = src, len in rcx, src in rsi, dest in rdi */
vec_copy:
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

/* vec_axpy: dest += alpha * src, alpha in ymm0 (broadcast), src in rsi, dest in rdi, len in rcx */
vec_axpy:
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
    addsd xmm1, [rdi]
    movsd [rdi], xmm1
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .vec_axpy_scalar
.vec_axpy_done:
    ret

/* vec_scale: dest *= alpha, alpha in ymm0 (broadcast), dest in rdi, len in rcx */
vec_scale:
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

/* vec_add: dest += src, src in rsi, dest in rdi, len in rcx */
vec_add:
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

/* dot_product: src1 in rsi, src2 in rdi, len in rcx, result in xmm0 */
dot_product:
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

/* stencil: compute A*src -> dest
 * rdi = src, rsi = dest, rdx = nx, rcx = ny, r8 = nz
 * Clobbers: rax, rbx, rcx, rdx, r8, r9, r10, r11, r12, r13, r14, xmm0, xmm1
 * Preserves: rbx, r12, r13, r14 (saved/restored)
 */
stencil:
    push rbx
    push r12
    push r13
    push r14
    /* rdi=src, rsi=dest, rdx=nx, rcx=ny, r8=nz */
    mov r9, rcx
    imul r9, r8          /* r9 = ny_nz */
    mov r12, r8
    shl r12, 3           /* r12 = nz*8 */
    mov r13, r9
    shl r13, 3           /* r13 = ny_nz*8 */
    xor r10, r10         /* i = 0 */
.loop_i:
    cmp r10, rdx
    jge .end_i
    xor r11, r11         /* j = 0 */
.loop_j:
    cmp r11, rcx
    jge .end_j
    xor rax, rax         /* k = 0 */
.loop_k:
    cmp rax, r8
    jge .end_k
    /* byte offset = ((i*ny_nz + j)*nz + k) * 8 */
    mov rbx, r10
    imul rbx, r9
    add rbx, r11
    imul rbx, r8
    add rbx, rax
    shl rbx, 3
    movsd xmm0, [rdi + rbx]   /* center */
    xorpd xmm1, xmm1          /* neighbor sum */
    /* back (k-1) */
    test rax, rax
    jz .skip_back
    addsd xmm1, [rdi + rbx - 8]
.skip_back:
    /* front (k+1) */
    lea r14, [rax + 1]
    cmp r14, r8
    jge .skip_front
    addsd xmm1, [rdi + rbx + 8]
.skip_front:
    /* left (j-1) */
    test r11, r11
    jz .skip_left
    addsd xmm1, [rdi + rbx - r12]
.skip_left:
    /* right (j+1) */
    lea r14, [r11 + 1]
    cmp r14, rcx
    jge .skip_right
    addsd xmm1, [rdi + rbx + r12]
.skip_right:
    /* down (i-1) */
    test r10, r10
    jz .skip_down
    addsd xmm1, [rdi + rbx - r13]
.skip_down:
    /* up (i+1) */
    lea r14, [r10 + 1]
    cmp r14, rdx
    jge .skip_up
    addsd xmm1, [rdi + rbx + r13]
.skip_up:
    mulsd xmm0, [rel six]
    subsd xmm0, xmm1
    movsd [rsi + rbx], xmm0
    inc rax
    jmp .loop_k
.end_k:
    inc r11
    jmp .loop_j
.end_j:
    inc r10
    jmp .loop_i
.end_i:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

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
    sub rsp, 128          /* 16-byte aligned local storage */

    /* Save arguments */
    mov [rbp-48], rdi     /* nx */
    mov [rbp-56], rsi     /* ny */
    mov [rbp-64], rdx     /* nz */
    mov [rbp-72], rcx     /* iters */
    mov [rbp-80], r8      /* b */
    mov [rbp-88], r9      /* x */
    mov rax, [rbp+16]     /* work (7th arg on stack) */
    mov [rbp-96], rax     /* work */

    /* Compute ny_nz = ny * nz */
    mov rax, [rbp-56]
    imul rax, [rbp-64]
    mov [rbp-104], rax    /* ny_nz */

    /* Compute N = nx * ny_nz */
    mov rax, [rbp-48]
    imul rax, [rbp-104]
    mov [rbp-112], rax    /* N */

    /* Persistent registers */
    mov rax, [rbp-96]
    mov r14, rax          /* work_r */
    mov r15, rax
    add r15, [rbp-112]    /* work_p = work + N */
    mov rbx, r15
    add rbx, [rbp-112]    /* work_Ap = work + 2N */
    mov r8, [rbp-80]      /* b */
    mov r9, [rbp-88]      /* x */
    mov r12, [rbp-72]     /* iters */
    mov r13, [rbp-112]    /* N */

    /* Initial residual: r = b - A*x */
    /* Compute A*x into work_Ap */
    mov rdi, r9           /* src = x */
    mov rsi, rbx          /* dest = work_Ap */
    mov rdx, [rbp-48]     /* nx */
    mov rcx, [rbp-56]     /* ny */
    mov r8, [rbp-64]      /* nz */
    call stencil

    /* work_r = b */
    mov rsi, r8
    mov rdi, r14
    mov rcx, r13
    call vec_copy

    /* work_r -= work_Ap */
    mov rsi, rbx
    mov rdi, r14
    mov rcx, r13
    movsd xmm0, [rel one]
    vbroadcastsd ymm0, xmm0
    vxorpd ymm1, ymm1, ymm1
    vsubpd ymm0, ymm1, ymm0   /* ymm0 = -1 */
    call vec_axpy

    /* p = r */
    mov rsi, r14
    mov rdi, r15
    mov rcx, r13
    call vec_copy

    /* rho = r.r */
    mov rsi, r14
    mov rdi, r14
    mov rcx, r13
    call dot_product
    movsd [rbp-120], xmm0    /* rho */

    /* Main iteration loop */
    test r12, r12
    jz .cg_done

.iter_loop:
    /* Ap = A * p */
    mov rdi, r15          /* src = p */
    mov rsi, rbx          /* dest = work_Ap */
    mov rdx, [rbp-48]     /* nx */
    mov rcx, [rbp-56]     /* ny */
    mov r8, [rbp-64]      /* nz */
    call stencil

    /* pAp = p . Ap */
    mov rsi, r15
    mov rdi, rbx
    mov rcx, r13
    call dot_product
    movsd [rbp-128], xmm0   /* pAp */

    /* alpha = rho / pAp */
    movsd xmm0, [rbp-120]
    divsd xmm0, [rbp-128]
    movsd [rbp-136], xmm0   /* alpha */

    /* x += alpha * p */
    mov rsi, r15
    mov rdi, r9           /* x */
    mov rcx, r13
    movsd xmm0, [rbp-136]
    vbroadcastsd ymm0, xmm0
    call vec_axpy

    /* r -= alpha * Ap */
    mov rsi, rbx
    mov rdi, r14
    mov rcx, r13
    movsd xmm0, [rbp-136]
    vbroadcastsd ymm0, xmm0
    vxorpd ymm1, ymm1, ymm1
    vsubpd ymm0, ymm1, ymm0   /* ymm0 = -alpha */
    call vec_axpy

    /* rho_new = r . r */
    mov rsi, r14
    mov rdi, r14
    mov rcx, r13
    call dot_product
    movsd [rbp-144], xmm0   /* rho_new */

    /* beta = rho_new / rho */
    movsd xmm0, [rbp-144]
    divsd xmm0, [rbp-120]
    movsd [rbp-152], xmm0   /* beta */

    /* p = r + beta * p */
    mov rdi, r15
    mov rcx, r13
    movsd xmm0, [rbp-152]
    vbroadcastsd ymm0, xmm0
    call vec_scale

    mov rsi, r14
    mov rdi, r15
    mov rcx, r13
    call vec_add

    /* rho = rho_new */
    movsd xmm0, [rbp-144]
    movsd [rbp-120], xmm0

    dec r12
    jnz .iter_loop

.cg_done:
    movsd xmm0, [rbp-120]   /* return final rho */

    /* Epilogue */
    add rsp, 128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size cg, .-cg
