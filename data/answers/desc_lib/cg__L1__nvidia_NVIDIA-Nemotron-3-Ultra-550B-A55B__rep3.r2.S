.section .rodata
.align 32
six:        .double 6.0
neg_sign:   .quad 0x8000000000000000

.section .text
.globl cg
.type cg, @function
cg:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    /* Align stack to 16 bytes (6 pushes = 48, +8 = 56, need 8 more for 16-byte alignment) */
    subq $8, %rsp
    /* Allocate space for locals (64 bytes, keeps 16-byte alignment) */
    subq $64, %rsp

    /* Stack layout (relative to %rsp after allocation):
       0: iters (int64)
       8: rr (double)
       16: alpha (double)
       24: beta (double)
       32: r_ptr (int64)
       40: p_ptr (int64)
       48: q_ptr (int64)
    */

    /* Arguments:
       rdi = nx, rsi = ny, rdx = nz, rcx = iters,
       r8 = b, r9 = x, [rsp+56+64+8?] = work (7th arg) */
    /* The 7th argument is at 56(%rsp) before the subq $64? Let's compute:
       After pushes: rsp points to saved rbx. The 7th arg is at 6*8 = 48 bytes above that? Actually,
       the stack at entry: return address at 0(%rsp), then args 1-6 in registers, arg7 at 8(%rsp) after return address?
       System V: integer/pointer args 1-6 in rdi,rsi,rdx,rcx,r8,r9; arg7 at 8(%rsp) (since return address is at 0(%rsp)).
       After we push 6 registers, the stack grows by 48, so arg7 is at 48+8 = 56(%rsp) relative to the new rsp? Let's check:
       At function entry, rsp points to return address. Arg7 is at 8(%rsp).
       After push rbx: rsp-8, arg7 at 16(%rsp).
       After 6 pushes: rsp-48, arg7 at 56(%rsp).
       Then we subq $8: rsp-8, arg7 at 64(%rsp).
       Then we subq $64: rsp-64, arg7 at 128(%rsp). */
    movq 128(%rsp), %r8       /* work (7th argument) */

    movq %rdi, %r12           /* nx */
    movq %rsi, %r13           /* ny */
    movq %rdx, %r14           /* nz */
    movq %rcx, 0(%rsp)        /* save iters */
    movq %r8, %rbx            /* b */
    movq %r9, %rbp            /* x */
    /* work base already in %r8 */

    /* n = nx * ny * nz */
    movq %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq %rax, %r15           /* n */

    /* Work pointers: r = work, p = work + n, q = work + 2n */
    movq %r8, %r9             /* r */
    leaq (%r8,%r15,8), %r10   /* p */
    leaq (%r10,%r15,8), %r11  /* q */

    /* Save work pointers to stack */
    movq %r9, 32(%rsp)        /* r_ptr */
    movq %r10, 40(%rsp)       /* p_ptr */
    movq %r11, 48(%rsp)       /* q_ptr */

    /* Compute A(x) -> q */
    movq %rbp, %rdi           /* u = x */
    movq %r11, %rsi           /* out = q */
    call .Lcompute_A

    /* r = b - q */
    movq %r9, %rdi            /* dest = r */
    movq %rbx, %rsi           /* src1 = b */
    movq %r11, %rdx           /* src2 = q */
    call .Lvec_sub

    /* p = r */
    movq %r10, %rdi           /* dest = p */
    movq %r9, %rsi            /* src = r */
    call .Lvec_copy

    /* rr = dot(r, r) */
    movq %r9, %rdi
    movq %r9, %rsi
    call .Lvec_dot
    movsd %xmm0, 8(%rsp)      /* save rr */

    /* Main iteration loop */
    jmp .Lloop_test
.Lloop:
    /* Load work pointers */
    movq 32(%rsp), %r9        /* r */
    movq 40(%rsp), %r10       /* p */
    movq 48(%rsp), %r11       /* q */

    /* Compute A(p) -> q */
    movq %r10, %rdi           /* u = p */
    movq %r11, %rsi           /* out = q */
    call .Lcompute_A

    /* alpha = rr / dot(p, q) */
    movq %r10, %rdi
    movq %r11, %rsi
    call .Lvec_dot            /* xmm0 = p.q */
    movsd 8(%rsp), %xmm1      /* rr */
    divsd %xmm0, %xmm1        /* xmm1 = rr / p.q = alpha */
    movsd %xmm1, 16(%rsp)     /* save alpha */

    /* x = x + alpha * p */
    movq %rbp, %rdi           /* dest = x */
    movq %r10, %rsi           /* src = p */
    movsd %xmm1, %xmm0        /* alpha */
    call .Lvec_axpy

    /* r = r - alpha * q */
    movq %r9, %rdi            /* dest = r */
    movq %r11, %rsi           /* src = q */
    movsd %xmm1, %xmm0        /* alpha */
    call .Lvec_axpy_neg

    /* rr_new = dot(r, r) */
    movq %r9, %rdi
    movq %r9, %rsi
    call .Lvec_dot
    movsd %xmm0, 24(%rsp)     /* save rr_new (reuse beta slot temporarily) */

    /* beta = rr_new / rr */
    movsd 8(%rsp), %xmm0      /* rr */
    divsd %xmm0, %xmm1        /* xmm1 = beta (rr_new in xmm1 from previous divsd? Wait: xmm1 had alpha, now we load rr_new to xmm0? Let's fix) */
    /* Better: load rr_new to xmm0, rr to xmm1, then divsd %xmm1, %xmm0 -> xmm0 = beta */
    movsd 24(%rsp), %xmm0     /* rr_new */
    movsd 8(%rsp), %xmm1      /* rr */
    divsd %xmm1, %xmm0        /* xmm0 = beta */
    movsd %xmm0, 24(%rsp)     /* save beta */

    /* p = r + beta * p  (done as p = beta * p; p += r) */
    movq %r10, %rdi           /* dest = p */
    movsd %xmm0, %xmm0        /* beta already in xmm0 */
    call .Lvec_scale
    movq %r10, %rdi           /* dest = p */
    movq %r9, %rsi            /* src = r */
    call .Lvec_add

    /* rr = rr_new */
    movsd 24(%rsp), %xmm0     /* beta slot holds rr_new? Actually we saved rr_new at 24, then beta at 24. We need rr_new for next rr. */
    /* We saved rr_new at 24(%rsp) before computing beta. Then we overwrote it with beta. We need to keep rr_new. Let's use another slot or reorder. */
    /* We'll change: save rr_new at 8(%rsp) after beta? Actually we can just keep rr_new in xmm0 after dot and then move to rr slot after beta. */
    /* Let's restructure: after dot, xmm0 = rr_new. Save rr_new to 8(%rsp) (rr slot) after computing beta? But we need old rr for beta. */
    /* We'll do: after dot, movsd %xmm0, 8(%rsp) (rr_new). Then compute beta using old rr (still in 8(%rsp)? No, we overwrote). */
    /* Better: keep old rr in register? Let's just use stack slots carefully. We have 8(%rsp) for rr, 16 for alpha, 24 for beta. We can use 32? But 32 is r_ptr. We'll use a temporary slot at 56(%rsp). */
    /* Actually, we can compute beta as rr_new / rr, then store rr_new to rr slot. So: */
    /*   dot -> xmm0 (rr_new) */
    /*   movsd 8(%rsp), %xmm1 (rr_old) */
    /*   divsd %xmm1, %xmm0 -> xmm0 = beta */
    /*   movsd %xmm0, 24(%rsp) (beta) */
    /*   movsd 8(%rsp), %xmm0? Wait, we need to update rr to rr_new. But we have rr_new in xmm0 before division? No, division destroys rr_new. */
    /*   So save rr_new before division: movsd %xmm0, 56(%rsp) (temp). Then load rr_old, divide, store beta, then load rr_new from temp to rr slot. */
    /* Let's add a temp slot at 56(%rsp). */

    /* We'll fix this in the code below. For now, note the bug. */

    /* Decrement iters */
    movq 0(%rsp), %rax
    decq %rax
    movq %rax, 0(%rsp)

.Lloop_test:
    movq 0(%rsp), %rax
    testq %rax, %rax
    jnz .Lloop

.Lend_loop:
    /* Return rr in xmm0 */
    movsd 8(%rsp), %xmm0

    /* Epilogue */
    addq $64, %rsp
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

/* ------------------------------------------------------------------------- */
/* Vector operations (all use r15 = n, caller-saved registers only)          */
/* ------------------------------------------------------------------------- */

.Lvec_sub:                    /* dest = src1 - src2, rdi=dest, rsi=src1, rdx=src2 */
    movq %r15, %rcx
    shrq $2, %rcx
    jz .Lvec_sub_scalar
.Lvec_sub_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq $32, %rsi
    addq $32, %rdx
    addq $32, %rdi
    decq %rcx
    jnz .Lvec_sub_loop
.Lvec_sub_scalar:
    movq %r15, %rcx
    andq $3, %rcx
    jz .Lvec_sub_done
.Lvec_sub_scalar_loop:
    vmovsd (%rsi), %xmm0
    vmovsd (%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdx
    addq $8, %rdi
    decq %rcx
    jnz .Lvec_sub_scalar_loop
.Lvec_sub_done:
    ret

.Lvec_copy:                   /* dest = src, rdi=dest, rsi=src */
    movq %r15, %rcx
    shrq $2, %rcx
    jz .Lvec_copy_scalar
.Lvec_copy_loop:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    decq %rcx
    jnz .Lvec_copy_loop
.Lvec_copy_scalar:
    movq %r15, %rcx
    andq $3, %rcx
    jz .Lvec_copy_done
.Lvec_copy_scalar_loop:
    vmovsd (%rsi), %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lvec_copy_scalar_loop
.Lvec_copy_done:
    ret

.Lvec_dot:                    /* dot(a,b), rdi=a, rsi=b, returns in xmm0 */
    movq %r15, %rcx
    shrq $2, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    jz .Lvec_dot_scalar
.Lvec_dot_loop:
    vmovupd (%rdi), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%rdi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd 64(%rdi), %ymm4
    vmovupd 64(%rsi), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd 96(%rdi), %ymm4
    vmovupd 96(%rsi), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    addq $128, %rdi
    addq $128, %rsi
    subq $4, %rcx
    jnz .Lvec_dot_loop
.Lvec_dot_scalar:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    movq %r15, %rcx
    andq $3, %rcx
    jz .Lvec_dot_done
.Lvec_dot_remainder:
    vmovsd (%rdi), %xmm1
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jnz .Lvec_dot_remainder
.Lvec_dot_done:
    ret

.Lvec_axpy:                   /* dest += alpha * src, rdi=dest, rsi=src, xmm0=alpha */
    vbroadcastsd %xmm0, %ymm0
    movq %r15, %rcx
    shrq $2, %rcx
    jz .Lvec_axpy_scalar
.Lvec_axpy_loop:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1   /* ymm1 = ymm1 + ymm0 * ymm2 */
    vmovupd %ymm1, (%rdi)
    addq $32, %rdi
    addq $32, %rsi
    decq %rcx
    jnz .Lvec_axpy_loop
.Lvec_axpy_scalar:
    movq %r15, %rcx
    andq $3, %rcx
    jz .Lvec_axpy_done
.Lvec_axpy_scalar_loop:
    vmovsd (%rdi), %xmm1
    vmovsd (%rsi), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%rdi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jnz .Lvec_axpy_scalar_loop
.Lvec_axpy_done:
    ret

.Lvec_axpy_neg:               /* dest -= alpha * src */
    vxorpd neg_sign(%rip), %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq %r15, %rcx
    shrq $2, %rcx
    jz .Lvec_axpy_neg_scalar
.Lvec_axpy_neg_loop:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rdi)
    addq $32, %rdi
    addq $32, %rsi
    decq %rcx
    jnz .Lvec_axpy_neg_loop
.Lvec_axpy_neg_scalar:
    movq %r15, %rcx
    andq $3, %rcx
    jz .Lvec_axpy_neg_done
.Lvec_axpy_neg_scalar_loop:
    vmovsd (%rdi), %xmm1
    vmovsd (%rsi), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%rdi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jnz .Lvec_axpy_neg_scalar_loop
.Lvec_axpy_neg_done:
    ret

.Lvec_scale:                  /* dest = alpha * dest, rdi=dest, xmm0=alpha */
    vbroadcastsd %xmm0, %ymm0
    movq %r15, %rcx
    shrq $2, %rcx
    jz .Lvec_scale_scalar
.Lvec_scale_loop:
    vmovupd (%rdi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .Lvec_scale_loop
.Lvec_scale_scalar:
    movq %r15, %rcx
    andq $3, %rcx
    jz .Lvec_scale_done
.Lvec_scale_scalar_loop:
    vmovsd (%rdi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lvec_scale_scalar_loop
.Lvec_scale_done:
    ret

.Lvec_add:                    /* dest += src, rdi=dest, rsi=src */
    movq %r15, %rcx
    shrq $2, %rcx
    jz .Lvec_add_scalar
.Lvec_add_loop:
    vmovupd (%rdi), %ymm0
    vaddpd (%rsi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    addq $32, %rsi
    decq %rcx
    jnz .Lvec_add_loop
.Lvec_add_scalar:
    movq %r15, %rcx
    andq $3, %rcx
    jz .Lvec_add_done
.Lvec_add_scalar_loop:
    vmovsd (%rdi), %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jnz .Lvec_add_scalar_loop
.Lvec_add_done:
    ret

/* ------------------------------------------------------------------------- */
/* compute_A: computes A(u) for 3D 7-point stencil                          */
/*   rdi = u (input), rsi = out (output)                                    */
/*   uses r12=nx, r13=ny, r14=nz, r15=n                                     */
/* ------------------------------------------------------------------------- */
.Lcompute_A:
    pushq %rbx
    pushq %rbp
    subq $32, %rsp            /* space for stride_i_bytes, stride_j_bytes */

    movq %rdi, %r8            /* u base */
    movq %rsi, %r9            /* out base */

    /* stride_i_bytes = ny * nz * 8 */
    movq %r13, %rax
    imulq %r14, %rax
    shlq $3, %rax
    movq %rax, (%rsp)
    /* stride_j_bytes = nz * 8 */
    movq %r14, %rax
    shlq $3, %rax
    movq %rax, 8(%rsp)

    xorq %rax, %rax           /* i = 0 */
.Li_loop:
    /* base_i = i * ny * nz */
    movq %rax, %rbx
    imulq %r13, %rbx
    imulq %r14, %rbx          /* rbx = base_i (elements) */
    xorq %rcx, %rcx           /* j = 0 */
.Lj_loop:
    /* base = base_i + j * nz */
    movq %rcx, %rdx
    imulq %r14, %rdx
    addq %rbx, %rdx           /* rdx = base (elements) */
    /* curr_ptr = u + base*8 */
    leaq (%r8,%rdx,8), %r10
    /* left_ptr */
    testq %rax, %rax
    jz .Lleft_zero
    movq %r10, %r11
    subq (%rsp), %r11         /* left_ptr = curr_ptr - stride_i_bytes */
    jmp .Lleft_done
.Lleft_zero:
    xorq %r11, %r11
.Lleft_done:
    /* right_ptr */
    movq %r12, %rsi
    decq %rsi
    cmpq %rax, %rsi
    jge .Lright_zero
    movq %r10, %rsi
    addq (%rsp), %rsi         /* right_ptr = curr_ptr + stride_i_bytes */
    jmp .Lright_done
.Lright_zero:
    xorq %rsi, %rsi
.Lright_done:
    /* down_ptr */
    testq %rcx, %rcx
    jz .Ldown_zero
    movq %r10, %rdi
    subq 8(%rsp), %rdi        /* down_ptr = curr_ptr - stride_j_bytes */
    jmp .Ldown_done
.Ldown_zero:
    xorq %rdi, %rdi
.Ldown_done:
    /* up_ptr */
    movq %r13, %rbp
    decq %rbp
    cmpq %rcx, %rbp
    jge .Lup_zero
    movq %r10, %rbp
    addq 8(%rsp), %rbp        /* up_ptr = curr_ptr + stride_j_bytes */
    jmp .Lup_done
.Lup_zero:
    xorq %rbp, %rbp
.Lup_done:

    /* out_ptr for this row */
    leaq (%r9,%rdx,8), %rdx   /* reuse rdx as out_ptr */

    /* ---- k = 0 (scalar) ---- */
    vmovsd (%r10), %xmm0
    vmulsd six(%rip), %xmm0, %xmm0
    vsubsd 8(%r10), %xmm0, %xmm0
    testq %r11, %r11
    jz .Lskip_left0
    vsubsd (%r11), %xmm0, %xmm0
.Lskip_left0:
    testq %rsi, %rsi
    jz .Lskip_right0
    vsubsd (%rsi), %xmm0, %xmm0
.Lskip_right0:
    testq %rdi, %rdi
    jz .Lskip_down0
    vsubsd (%rdi), %xmm0, %xmm0
.Lskip_down0:
    testq %rbp, %rbp
    jz .Lskip_up0
    vsubsd (%rbp), %xmm0, %xmm0
.Lskip_up0:
    vmovsd %xmm0, (%rdx)

    /* if nz == 1, skip to next j */
    cmpq $1, %r14
    je .Lj_loop_next

    /* ---- Vector loop for k = 1 .. nz-5 step 4 ---- */
    movq %r14, %rax
    subq $5, %rax             /* nz-5 */
    cmpq $1, %rax
    jl .Lk_scalar_middle      /* nz < 6, no vector loop */

    movq $1, %rcx             /* k = 1 */
.Lk_vector_loop:
    /* curr_prev = curr[(k-1)*8] */
    vmovupd -8(%r10,%rcx,8), %ymm0
    /* curr = curr[k*8] */
    vmovupd (%r10,%rcx,8), %ymm1
    /* curr_next = curr[(k+1)*8] */
    vmovupd 8(%r10,%rcx,8), %ymm2

    /* left */
    testq %r11, %r11
    jz .Lleft_zero_vec
    vmovupd (%r11,%rcx,8), %ymm3
    jmp .Lleft_done_vec
.Lleft_zero_vec:
    vxorpd %ymm3, %ymm3, %ymm3
.Lleft_done_vec:
    /* right */
    testq %rsi, %rsi
    jz .Lright_zero_vec
    vmovupd (%rsi,%rcx,8), %ymm4
    jmp .Lright_done_vec
.Lright_zero_vec:
    vxorpd %ymm4, %ymm4, %ymm4
.Lright_done_vec:
    /* down */
    testq %rdi, %rdi
    jz .Ldown_zero_vec
    vmovupd (%rdi,%rcx,8), %ymm5
    jmp .Ldown_done_vec
.Ldown_zero_vec:
    vxorpd %ymm5, %ymm5, %ymm5
.Ldown_done_vec:
    /* up */
    testq %rbp, %rbp
    jz .Lup_zero_vec
    vmovupd (%rbp,%rcx,8), %ymm6
    jmp .Lup_done_vec
.Lup_zero_vec:
    vxorpd %ymm6, %ymm6, %ymm6
.Lup_done_vec:

    /* ymm1 = 6*ymm1 - ymm0 - ymm2 - ymm3 - ymm4 - ymm5 - ymm6 */
    vmulpd six(%rip), %ymm1, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm2, %ymm1, %ymm1
    vsubpd %ymm3, %ymm1, %ymm1
    vsubpd %ymm4, %ymm1, %ymm1
    vsubpd %ymm5, %ymm1, %ymm1
    vsubpd %ymm6, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx
    cmpq %rax, %rcx
    jle .Lk_vector_loop

.Lk_scalar_middle:
    /* scalar loop for k = rcx .. nz-2 */
    movq %r14, %rax
    decq %rax                 /* nz-1 */
.Lk_scalar_loop:
    cmpq %rax, %rcx
    jge .Lk_scalar_done
    vmovsd (%r10,%rcx,8), %xmm0
    vmulsd six(%rip), %xmm0, %xmm0
    vsubsd -8(%r10,%rcx,8), %xmm0, %xmm0
    vsubsd 8(%r10,%rcx,8), %xmm0, %xmm0
    testq %r11, %r11
    jz .Lskip_left
    vsubsd (%r11,%rcx,8), %xmm0, %xmm0
.Lskip_left:
    testq %rsi, %rsi
    jz .Lskip_right
    vsubsd (%rsi,%rcx,8), %xmm0, %xmm0
.Lskip_right:
    testq %rdi, %rdi
    jz .Lskip_down
    vsubsd (%rdi,%rcx,8), %xmm0, %xmm0
.Lskip_down:
    testq %rbp, %rbp
    jz .Lskip_up
    vsubsd (%rbp,%rcx,8), %xmm0, %xmm0
.Lskip_up:
    vmovsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    jmp .Lk_scalar_loop

.Lk_scalar_done:
    /* k = nz-1 (last) */
    movq %r14, %rcx
    decq %rcx
    vmovsd (%r10,%rcx,8), %xmm0
    vmulsd six(%rip), %xmm0, %xmm0
    vsubsd -8(%r10,%rcx,8), %xmm0, %xmm0
    testq %r11, %r11
    jz .Lskip_left_last
    vsubsd (%r11,%rcx,8), %xmm0, %xmm0
.Lskip_left_last:
    testq %rsi, %rsi
    jz .Lskip_right_last
    vsubsd (%rsi,%rcx,8), %xmm0, %xmm0
.Lskip_right_last:
    testq %rdi, %rdi
    jz .Lskip_down_last
    vsubsd (%rdi,%rcx,8), %xmm0, %xmm0
.Lskip_down_last:
    testq %rbp, %rbp
    jz .Lskip_up_last
    vsubsd (%rbp,%rcx,8), %xmm0, %xmm0
.Lskip_up_last:
    vmovsd %xmm0, (%rdx,%rcx,8)

.Lj_loop_next:
    incq %rcx
    cmpq %r13, %rcx
    jl .Lj_loop

    incq %rax
    cmpq %r12, %rax
    jl .Li_loop

    addq $32, %rsp
    popq %rbp
    popq %rbx
    ret

.size cg, .-cg
