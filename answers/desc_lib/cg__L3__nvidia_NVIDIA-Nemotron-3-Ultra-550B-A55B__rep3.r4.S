.section .rodata
.align 8
six: .double 6.0
one: .double 1.0

.text
.align 16

/* vec_copy: dest = src, len in %rcx, src in %rsi, dest in %rdi */
vec_copy:
    mov %rcx, %rax
    shr $2, %rax
    jz .Lvec_copy_rem
.Lvec_copy_vec:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rax
    jnz .Lvec_copy_vec
.Lvec_copy_rem:
    and $3, %rcx
    jz .Lvec_copy_done
.Lvec_copy_scalar:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Lvec_copy_scalar
.Lvec_copy_done:
    ret

/* vec_axpy: dest += alpha * src, alpha in %ymm0 (broadcast), src in %rsi, dest in %rdi, len in %rcx */
vec_axpy:
    mov %rcx, %rax
    shr $2, %rax
    jz .Lvec_axpy_rem
.Lvec_axpy_vec:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rax
    jnz .Lvec_axpy_vec
.Lvec_axpy_rem:
    and $3, %rcx
    jz .Lvec_axpy_done
.Lvec_axpy_scalar:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi), %xmm1
    movsd %xmm1, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Lvec_axpy_scalar
.Lvec_axpy_done:
    ret

/* vec_scale: dest *= alpha, alpha in %ymm0 (broadcast), dest in %rdi, len in %rcx */
vec_scale:
    mov %rcx, %rax
    shr $2, %rax
    jz .Lvec_scale_rem
.Lvec_scale_vec:
    vmovupd (%rdi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rdi
    dec %rax
    jnz .Lvec_scale_vec
.Lvec_scale_rem:
    and $3, %rcx
    jz .Lvec_scale_done
.Lvec_scale_scalar:
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    add $8, %rdi
    dec %rcx
    jnz .Lvec_scale_scalar
.Lvec_scale_done:
    ret

/* vec_add: dest += src, src in %rsi, dest in %rdi, len in %rcx */
vec_add:
    mov %rcx, %rax
    shr $2, %rax
    jz .Lvec_add_rem
.Lvec_add_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rax
    jnz .Lvec_add_vec
.Lvec_add_rem:
    and $3, %rcx
    jz .Lvec_add_done
.Lvec_add_scalar:
    movsd (%rsi), %xmm0
    addsd (%rdi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Lvec_add_scalar
.Lvec_add_done:
    ret

/* dot_product: src1 in %rsi, src2 in %rdi, len in %rcx, result in %xmm0 */
dot_product:
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rcx, %rax
    shr $2, %rax
    jz .Ldot_rem
.Ldot_vec:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add $32, %rsi
    add $32, %rdi
    dec %rax
    jnz .Ldot_vec
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot_rem:
    and $3, %rcx
    jz .Ldot_done
    vxorpd %xmm1, %xmm1, %xmm1
.Ldot_scalar:
    movsd (%rsi), %xmm2
    mulsd (%rdi), %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Ldot_scalar
    addsd %xmm1, %xmm0
.Ldot_done:
    ret

/* stencil: compute A*src -> dest
 * %rdi = src, %rsi = dest, %rdx = nx, %rcx = ny, %r8 = nz
 * Clobbers: %rax, %rbx, %rcx, %rdx, %r8, %r9, %r10, %r11, %xmm0, %xmm1
 * Preserves: %rbx, %r12, %r13, %r14, %r15 (saved/restored)
 */
stencil:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* %rdi=src, %rsi=dest, %rdx=nx, %rcx=ny, %r8=nz */
    mov %rcx, %r9
    imul %r8, %r9          /* %r9 = ny_nz */
    mov %r8, %r12
    shl $3, %r12           /* %r12 = nz*8 */
    mov %r9, %r13
    shl $3, %r13           /* %r13 = ny_nz*8 */
    xor %r10, %r10         /* i = 0 */
.Lloop_i:
    cmp %rdx, %r10
    jge .Lend_i
    xor %r11, %r11         /* j = 0 */
.Lloop_j:
    cmp %rcx, %r11
    jge .Lend_j
    xor %rax, %rax         /* k = 0 */
.Lloop_k:
    cmp %r8, %rax
    jge .Lend_k
    /* byte offset = (i*ny_nz + j*nz + k) * 8 */
    mov %r10, %rbx
    imul %r9, %rbx         /* i * ny_nz */
    mov %r11, %r14
    imul %r8, %r14         /* j * nz */
    add %r14, %rbx
    add %rax, %rbx         /* + k */
    shl $3, %rbx           /* * 8 */
    movsd (%rdi, %rbx), %xmm0   /* center */
    xorpd %xmm1, %xmm1          /* neighbor sum */
    /* back (k-1) */
    test %rax, %rax
    jz .Lskip_back
    addsd -8(%rdi, %rbx), %xmm1
.Lskip_back:
    /* front (k+1) */
    lea 1(%rax), %r14
    cmp %r8, %r14
    jge .Lskip_front
    addsd 8(%rdi, %rbx), %xmm1
.Lskip_front:
    /* left (j-1) */
    test %r11, %r11
    jz .Lskip_left
    addsd (%rdi, %rbx, 1, -%r12), %xmm1  /* %rbx - %r12 */
.Lskip_left:
    /* right (j+1) */
    lea 1(%r11), %r14
    cmp %rcx, %r14
    jge .Lskip_right
    addsd (%rdi, %rbx, 1, %r12), %xmm1   /* %rbx + %r12 */
.Lskip_right:
    /* down (i-1) */
    test %r10, %r10
    jz .Lskip_down
    addsd (%rdi, %rbx, 1, -%r13), %xmm1  /* %rbx - %r13 */
.Lskip_down:
    /* up (i+1) */
    lea 1(%r10), %r14
    cmp %rdx, %r14
    jge .Lskip_up
    addsd (%rdi, %rbx, 1, %r13), %xmm1   /* %rbx + %r13 */
.Lskip_up:
    mulsd six(%rip), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %rbx)
    inc %rax
    jmp .Lloop_k
.Lend_k:
    inc %r11
    jmp .Lloop_j
.Lend_j:
    inc %r10
    jmp .Lloop_i
.Lend_i:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.align 16
.globl cg
.type cg, @function
cg:
    /* Prologue */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp          /* 16-byte aligned local storage */

    /* Save arguments */
    mov %rdi, -48(%rbp)     /* nx */
    mov %rsi, -56(%rbp)     /* ny */
    mov %rdx, -64(%rbp)     /* nz */
    mov %rcx, -72(%rbp)     /* iters */
    mov %r8, -80(%rbp)      /* b */
    mov %r9, -88(%rbp)      /* x */
    mov 16(%rbp), %rax      /* work (7th arg on stack) */
    mov %rax, -96(%rbp)     /* work */

    /* Compute ny_nz = ny * nz */
    mov -56(%rbp), %rax
    imul -64(%rbp), %rax
    mov %rax, -104(%rbp)    /* ny_nz */

    /* Compute N = nx * ny_nz */
    mov -48(%rbp), %rax
    imul -104(%rbp), %rax
    mov %rax, -112(%rbp)    /* N */

    /* Persistent registers */
    mov -96(%rbp), %rax
    mov %rax, %r14          /* work_r */
    mov %rax, %r15
    add -112(%rbp), %r15    /* work_p = work + N */
    mov %r15, %rbx
    add -112(%rbp), %rbx    /* work_Ap = work + 2N */
    mov -80(%rbp), %r8      /* b */
    mov -88(%rbp), %r9      /* x */
    mov -72(%rbp), %r12     /* iters */
    mov -112(%rbp), %r13    /* N */

    /* Initial residual: r = b - A*x */
    /* Compute A*x into work_Ap */
    mov %r9, %rdi           /* src = x */
    mov %rbx, %rsi          /* dest = work_Ap */
    mov -48(%rbp), %rdx     /* nx */
    mov -56(%rbp), %rcx     /* ny */
    mov -64(%rbp), %r8      /* nz */
    call stencil

    /* work_r = b */
    mov %r8, %rsi
    mov %r14, %rdi
    mov %r13, %rcx
    call vec_copy

    /* work_r -= work_Ap */
    mov %rbx, %rsi
    mov %r14, %rdi
    mov %r13, %rcx
    movsd one(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vsubpd %ymm1, %ymm0, %ymm0   /* %ymm0 = -1 */
    call vec_axpy

    /* p = r */
    mov %r14, %rsi
    mov %r15, %rdi
    mov %r13, %rcx
    call vec_copy

    /* rho = r.r */
    mov %r14, %rsi
    mov %r14, %rdi
    mov %r13, %rcx
    call dot_product
    movsd %xmm0, -120(%rbp)    /* rho */

    /* Main iteration loop */
    test %r12, %r12
    jz .Lcg_done

.Liter_loop:
    /* Ap = A * p */
    mov %r15, %rdi          /* src = p */
    mov %rbx, %rsi          /* dest = work_Ap */
    mov -48(%rbp), %rdx     /* nx */
    mov -56(%rbp), %rcx     /* ny */
    mov -64(%rbp), %r8      /* nz */
    call stencil

    /* pAp = p . Ap */
    mov %r15, %rsi
    mov %rbx, %rdi
    mov %r13, %rcx
    call dot_product
    movsd %xmm0, -128(%rbp)   /* pAp */

    /* alpha = rho / pAp */
    movsd -120(%rbp), %xmm0
    divsd -128(%rbp), %xmm0
    movsd %xmm0, -136(%rbp)   /* alpha */

    /* x += alpha * p */
    mov %r15, %rsi
    mov %r9, %rdi           /* x */
    mov %r13, %rcx
    movsd -136(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    call vec_axpy

    /* r -= alpha * Ap */
    mov %rbx, %rsi
    mov %r14, %rdi
    mov %r13, %rcx
    movsd -136(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vsubpd %ymm1, %ymm0, %ymm0   /* %ymm0 = -alpha */
    call vec_axpy

    /* rho_new = r . r */
    mov %r14, %rsi
    mov %r14, %rdi
    mov %r13, %rcx
    call dot_product
    movsd %xmm0, -144(%rbp)   /* rho_new */

    /* beta = rho_new / rho */
    movsd -144(%rbp), %xmm0
    divsd -120(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)   /* beta */

    /* p = r + beta * p */
    mov %r15, %rdi
    mov %r13, %rcx
    movsd -152(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    call vec_scale

    mov %r14, %rsi
    mov %r15, %rdi
    mov %r13, %rcx
    call vec_add

    /* rho = rho_new */
    movsd -144(%rbp), %xmm0
    movsd %xmm0, -120(%rbp)

    dec %r12
    jnz .Liter_loop

.Lcg_done:
    movsd -120(%rbp), %xmm0   /* return final rho */

    /* Epilogue */
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size cg, .-cg
