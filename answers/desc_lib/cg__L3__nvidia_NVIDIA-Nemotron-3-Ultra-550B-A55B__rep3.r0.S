.section .rodata
.align 8
six: .double 6.0
one: .double 1.0

.text

/* Vector copy: dest = src */
.macro VEC_COPY dest, src, len
    mov rsi, \src
    mov rdi, \dest
    mov rcx, \len
    mov rax, rcx
    shr rax, 2
    jz .copy_rem_\@
.copy_vec_\@:
    vmovupd ymm0, [rsi]
    vmovupd [rdi], ymm0
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .copy_vec_\@
.copy_rem_\@:
    and rcx, 3
    jz .copy_done_\@
.copy_scalar_\@:
    movsd xmm0, [rsi]
    movsd [rdi], xmm0
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .copy_scalar_\@
.copy_done_\@:
.end_macro

/* dest += alpha * src */
.macro VEC_AXPY dest, alpha_ptr, src, len
    mov rsi, \src
    mov rdi, \dest
    mov rcx, \len
    movsd xmm0, \alpha_ptr
    vbroadcastsd ymm0, xmm0
    mov rax, rcx
    shr rax, 2
    jz .axpy_rem_\@
.axpy_vec_\@:
    vmovupd ymm1, [rsi]
    vmulpd ymm1, ymm1, ymm0
    vmovupd ymm2, [rdi]
    vaddpd ymm2, ymm2, ymm1
    vmovupd [rdi], ymm2
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .axpy_vec_\@
.axpy_rem_\@:
    and rcx, 3
    jz .axpy_done_\@
.axpy_scalar_\@:
    movsd xmm1, [rsi]
    mulsd xmm1, xmm0
    movsd xmm2, [rdi]
    addsd xmm2, xmm1
    movsd [rdi], xmm2
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .axpy_scalar_\@
.axpy_done_\@:
.end_macro

/* dest -= alpha * src */
.macro VEC_AXPY_NEG dest, alpha_ptr, src, len
    mov rsi, \src
    mov rdi, \dest
    mov rcx, \len
    movsd xmm0, \alpha_ptr
    vbroadcastsd ymm0, xmm0
    vxorpd ymm1, ymm1, ymm1
    vsubpd ymm0, ymm1, ymm0          // negate alpha
    mov rax, rcx
    shr rax, 2
    jz .axpyn_rem_\@
.axpyn_vec_\@:
    vmovupd ymm1, [rsi]
    vmulpd ymm1, ymm1, ymm0
    vmovupd ymm2, [rdi]
    vaddpd ymm2, ymm2, ymm1
    vmovupd [rdi], ymm2
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .axpyn_vec_\@
.axpyn_rem_\@:
    and rcx, 3
    jz .axpyn_done_\@
.axpyn_scalar_\@:
    movsd xmm1, [rsi]
    mulsd xmm1, xmm0
    movsd xmm2, [rdi]
    subsd xmm2, xmm1
    movsd [rdi], xmm2
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .axpyn_scalar_\@
.axpyn_done_\@:
.end_macro

/* dest = alpha * dest */
.macro VEC_SCALE dest, alpha_ptr, len
    mov rdi, \dest
    mov rcx, \len
    movsd xmm0, \alpha_ptr
    vbroadcastsd ymm0, xmm0
    mov rax, rcx
    shr rax, 2
    jz .scale_rem_\@
.scale_vec_\@:
    vmovupd ymm1, [rdi]
    vmulpd ymm1, ymm1, ymm0
    vmovupd [rdi], ymm1
    add rdi, 32
    dec rax
    jnz .scale_vec_\@
.scale_rem_\@:
    and rcx, 3
    jz .scale_done_\@
.scale_scalar_\@:
    movsd xmm1, [rdi]
    mulsd xmm1, xmm0
    movsd [rdi], xmm1
    add rdi, 8
    dec rcx
    jnz .scale_scalar_\@
.scale_done_\@:
.end_macro

/* dest += src */
.macro VEC_ADD dest, src, len
    mov rsi, \src
    mov rdi, \dest
    mov rcx, \len
    mov rax, rcx
    shr rax, 2
    jz .add_rem_\@
.add_vec_\@:
    vmovupd ymm0, [rsi]
    vmovupd ymm1, [rdi]
    vaddpd ymm1, ymm1, ymm0
    vmovupd [rdi], ymm1
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .add_vec_\@
.add_rem_\@:
    and rcx, 3
    jz .add_done_\@
.add_scalar_\@:
    movsd xmm0, [rsi]
    addsd xmm0, [rdi]
    movsd [rdi], xmm0
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .add_scalar_\@
.add_done_\@:
.end_macro

/* dot product of two vectors, result in xmm0 */
.macro DOT_PRODUCT ptr1, ptr2, len_reg
    mov rsi, \ptr1
    mov rdi, \ptr2
    mov rcx, \len_reg
    vxorpd ymm0, ymm0, ymm0
    mov rax, rcx
    shr rax, 2
    jz .dot_rem_\@
.dot_vec_\@:
    vmovupd ymm4, [rsi]
    vmovupd ymm5, [rdi]
    vmulpd ymm4, ymm4, ymm5
    vaddpd ymm0, ymm0, ymm4
    add rsi, 32
    add rdi, 32
    dec rax
    jnz .dot_vec_\@
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
.dot_rem_\@:
    and rcx, 3
    jz .dot_done_\@
    vxorpd xmm1, xmm1, xmm1
.dot_scalar_\@:
    movsd xmm2, [rsi]
    mulsd xmm2, [rdi]
    addsd xmm1, xmm2
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .dot_scalar_\@
    addsd xmm0, xmm1
.dot_done_\@:
.end_macro

/* Apply 7-point 3D Laplacian: dest = A * src
   Registers on entry (all caller-saved, clobbered by macro):
     r8  = base pointer of src
     r9  = base pointer of dest
     r10 = nz (elements)
     r11 = ny
     r12 = nx
     r13 = ny_nz (elements)
   Clobbers: rax, rcx, rdx, rbx, rsi, rdi, r14, r15, xmm0-xmm2
*/
.macro DO_STENCIL
    xor rax, rax                 // i = 0
.loop_i_\@:
    cmp rax, r12
    jge .end_i_\@
    xor rcx, rcx                 // j = 0
.loop_j_\@:
    cmp rcx, r11
    jge .end_j_\@
    xor rdx, rdx                 // k = 0
.loop_k_\@:
    cmp rdx, r10
    jge .end_k_\@

    // compute byte offset = (rax*r13 + rcx)*r10 + rdx) * 8
    mov rbx, rax
    imul rbx, r13
    add rbx, rcx
    imul rbx, r10
    add rbx, rdx
    shl rbx, 3
    mov rsi, r8
    add rsi, rbx                 // rsi = src element pointer
    mov rdi, r9
    add rdi, rbx                 // rdi = dest element pointer

    movsd xmm0, [rsi]            // center value
    xorpd xmm1, xmm1             // neighbor sum

    // back (k-1)
    test rdx, rdx
    jz .skip_back_\@
    movsd xmm2, [rsi - 8]
    addsd xmm1, xmm2
.skip_back_\@:

    // front (k+1)
    lea rbx, [rdx + 1]
    cmp rbx, r10
    jge .skip_front_\@
    movsd xmm2, [rsi + 8]
    addsd xmm1, xmm2
.skip_front_\@:

    // left (j-1)
    test rcx, rcx
    jz .skip_left_\@
    lea rbx, [r10 * 8]           // nz * 8
    movsd xmm2, [rsi - rbx]
    addsd xmm1, xmm2
.skip_left_\@:

    // right (j+1)
    lea rbx, [rcx + 1]
    cmp rbx, r11
    jge .skip_right_\@
    lea rbx, [r10 * 8]
    movsd xmm2, [rsi + rbx]
    addsd xmm1, xmm2
.skip_right_\@:

    // down (i-1)
    test rax, rax
    jz .skip_down_\@
    lea rbx, [r13 * 8]           // ny_nz * 8
    movsd xmm2, [rsi - rbx]
    addsd xmm1, xmm2
.skip_down_\@:

    // up (i+1)
    lea rbx, [rax + 1]
    cmp rbx, r12
    jge .skip_up_\@
    lea rbx, [r13 * 8]
    movsd xmm2, [rsi + rbx]
    addsd xmm1, xmm2
.skip_up_\@:

    mulsd xmm0, [rel six]        // 6 * center
    subsd xmm0, xmm1             // 6*center - sum(neighbors)
    movsd [rdi], xmm0

    inc rdx
    jmp .loop_k_\@
.end_k_\@:
    inc rcx
    jmp .loop_j_\@
.end_j_\@:
    inc rax
    jmp .loop_i_\@
.end_i_\@:
.end_macro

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
    sub rsp, 136                 // 32-byte aligned locals

    /* Save arguments */
    mov rax, [rbp + 16]          // 7th argument: work pointer
    mov [rsp + 72], rax          // work_ptr

    mov [rsp + 32], rdi          // nx
    mov [rsp + 40], rsi          // ny
    mov [rsp + 48], rdx          // nz

    /* Compute ny_nz = ny * nz */
    mov rax, rsi
    imul rax, rdx
    mov [rsp + 56], rax          // ny_nz

    /* Compute N = nx * ny_nz */
    mov rax, rdi
    imul rax, [rsp + 56]
    mov [rsp + 64], rax          // N

    /* Persistent registers */
    mov r12, rcx                 // iters
    mov r13, [rsp + 64]          // N
    mov rax, [rsp + 72]
    mov r14, rax                 // work_r
    mov r15, r14
    add r15, r13                 // work_p = work + N
    mov rbx, r15
    add rbx, r13                 // work_Ap = work + 2N
    /* r8 = b, r9 = x (already in registers) */

    /* Initial residual: r = b - A*x */
    /* Compute A*x into work_Ap */
    push r8
    push r9
    push r12
    push r13
    push r14
    push r15
    push rbx
    mov r8, r9                   // src = x
    mov r9, rbx                  // dest = work_Ap
    mov r10, [rsp + 48]          // nz
    mov r11, [rsp + 40]          // ny
    mov r12, [rsp + 32]          // nx
    mov r13, [rsp + 56]          // ny_nz
    DO_STENCIL
    pop rbx
    pop r15
    pop r14
    pop r13
    pop r12
    pop r9
    pop r8

    /* work_r = b - work_Ap */
    VEC_COPY r14, r8, r13
    VEC_AXPY_NEG r14, [rel one], rbx, r13

    /* p = r */
    VEC_COPY r15, r14, r13

    /* rho = r.r */
    DOT_PRODUCT r14, r14, r13
    movsd [rsp + 0], xmm0        // rho

    /* Main iteration loop */
    test r12, r12
    jz .cg_done

.iter_loop:
    /* Ap = A * p */
    push r12
    push r13
    push r14
    push r15
    push rbx
    mov r8, r15                  // src = p
    mov r9, rbx                  // dest = work_Ap
    mov r10, [rsp + 48]          // nz
    mov r11, [rsp + 40]          // ny
    mov r12, [rsp + 32]          // nx
    mov r13, [rsp + 56]          // ny_nz
    DO_STENCIL
    pop rbx
    pop r15
    pop r14
    pop r13
    pop r12

    /* pAp = p . Ap */
    DOT_PRODUCT r15, rbx, r13
    movsd [rsp + 24], xmm0       // pAp

    /* alpha = rho / pAp */
    movsd xmm0, [rsp + 0]
    divsd xmm0, [rsp + 24]
    movsd [rsp + 8], xmm0        // alpha

    /* x += alpha * p */
    VEC_AXPY r9, [rsp + 8], r15, r13

    /* r -= alpha * Ap */
    VEC_AXPY_NEG r14, [rsp + 8], rbx, r13

    /* rho_new = r . r */
    DOT_PRODUCT r14, r14, r13
    movsd [rsp + 16], xmm0       // rho_new

    /* beta = rho_new / rho */
    movsd xmm0, [rsp + 16]
    divsd xmm0, [rsp + 0]
    movsd [rsp + 88], xmm0       // beta

    /* p = r + beta * p */
    VEC_SCALE r15, [rsp + 88], r13
    VEC_ADD r15, r14, r13

    /* rho = rho_new */
    movsd xmm0, [rsp + 16]
    movsd [rsp + 0], xmm0

    dec r12
    jnz .iter_loop

.cg_done:
    movsd xmm0, [rsp + 0]        // return final rho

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
