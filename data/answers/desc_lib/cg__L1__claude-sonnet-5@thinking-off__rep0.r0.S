/* cg.S - Conjugate Gradient solver for a 3D 7-point stencil (Poisson-like)
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work layout: r = work + 0*n, p = work + 1*n, q = work + 2*n
 * where n = nx*ny*nz.
 *
 * System V AMD64 calling convention:
 *   rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work (7th arg, on stack)
 */

    .text

/* ---------------------------------------------------------------------
 * Internal helper: apply_A
 * out[idx] = 6*u[idx] - sum_{6 neighbors inside grid} u[neighbor]
 *
 * Expects (persistent, set by caller, not clobbered by this routine):
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 * Arguments (passed in registers, clobbered):
 *   rbx = pointer to u   (input)
 *   rbp = pointer to out (output)
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0
 * Does not touch r12,r13,r14,r15, rbx, rbp (rbx/rbp are inputs, preserved value-wise
 * except we don't modify the pointers themselves).
 * --------------------------------------------------------------------- */
    .p2align 4
apply_A:
    xor r8, r8            /* i = 0 */
.A_i_loop:
    cmp r8, r12
    jge .A_done
    xor r9, r9            /* j = 0 */
.A_j_loop:
    cmp r9, r13
    jge .A_i_next
    /* base = (i*ny + j)*nz */
    mov rax, r8
    imul rax, r13
    add rax, r9
    imul rax, r14
    xor r10, r10          /* k = 0 */
.A_k_loop:
    cmp r10, r14
    jge .A_j_next
    lea r11, [rax + r10]    /* idx = base + k */

    vmovsd xmm0, qword ptr [rbx + r11*8]
    vmulsd xmm0, xmm0, qword ptr [six_const]

    /* neighbor i-1 : idx - ny*nz, valid if i>0 */
    test r8, r8
    jz .A_no_im1
    mov rdx, r13
    imul rdx, r14
    mov rsi, r11
    sub rsi, rdx
    vsubsd xmm0, xmm0, qword ptr [rbx + rsi*8]
.A_no_im1:
    /* neighbor i+1 : idx + ny*nz, valid if i+1 < nx */
    lea rcx, [r8 + 1]
    cmp rcx, r12
    jge .A_no_ip1
    mov rdx, r13
    imul rdx, r14
    mov rsi, r11
    add rsi, rdx
    vsubsd xmm0, xmm0, qword ptr [rbx + rsi*8]
.A_no_ip1:
    /* neighbor j-1 : idx - nz, valid if j>0 */
    test r9, r9
    jz .A_no_jm1
    mov rsi, r11
    sub rsi, r14
    vsubsd xmm0, xmm0, qword ptr [rbx + rsi*8]
.A_no_jm1:
    /* neighbor j+1 : idx + nz, valid if j+1 < ny */
    lea rcx, [r9 + 1]
    cmp rcx, r13
    jge .A_no_jp1
    mov rsi, r11
    add rsi, r14
    vsubsd xmm0, xmm0, qword ptr [rbx + rsi*8]
.A_no_jp1:
    /* neighbor k-1 : idx - 1, valid if k>0 */
    test r10, r10
    jz .A_no_km1
    mov rsi, r11
    sub rsi, 1
    vsubsd xmm0, xmm0, qword ptr [rbx + rsi*8]
.A_no_km1:
    /* neighbor k+1 : idx + 1, valid if k+1 < nz */
    lea rcx, [r10 + 1]
    cmp rcx, r14
    jge .A_no_kp1
    mov rsi, r11
    add rsi, 1
    vsubsd xmm0, xmm0, qword ptr [rbx + rsi*8]
.A_no_kp1:

    vmovsd qword ptr [rbp + r11*8], xmm0

    inc r10
    jmp .A_k_loop
.A_j_next:
    inc r9
    jmp .A_j_loop
.A_i_next:
    inc r8
    jmp .A_i_loop
.A_done:
    ret

    .p2align 3
six_const:
    .quad 0x4018000000000000   /* 6.0 */

/* ---------------------------------------------------------------------
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 * --------------------------------------------------------------------- */
    .globl cg
    .type cg, @function
    .p2align 4
cg:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    /* Need to preserve across calls: nx,ny,nz (r12,r13,r14), plus b,x,r_ptr,p_ptr,q_ptr,n,iters */
    /* Use additional stack slots for these, since we're out of callee-saved regs for everything. */
    sub rsp, 64          /* scratch area; keeps stack 16-byte aligned (6 pushes=48 bytes + 64 = 112, plus 8 return addr => check below) */

    /* Load 7th argument (work) from stack: after our prologue, original stack layout:
       Before our pushes, return address was at [rsp0]; 7th arg (work) is at [rsp0+8].
       We pushed 6 regs (48 bytes) then subtracted 64 more -> total offset from current rsp
       to original rsp0 is 48+64=112. So work is at [rsp + 112 + 8] = [rsp+120].
    */
    mov rax, [rsp + 120]      /* work pointer */

    /* Compute n = nx*ny*nz */
    mov r12, rdi              /* nx */
    mov r13, rsi              /* ny */
    mov r14, rdx              /* nz */
    mov r10, r12
    imul r10, r13
    imul r10, r14             /* r10 = n */

    /* Save persistent values to stack slots (within our 64-byte scratch area) */
    /* Layout of scratch (relative to rsp):
         [rsp+0]  = iters (long)
         [rsp+8]  = b pointer
         [rsp+16] = x pointer
         [rsp+24] = r pointer  (work + 0)
         [rsp+32] = p pointer  (work + n)
         [rsp+40] = q pointer  (work + 2n)
         [rsp+48] = n (long)
         [rsp+56] = rr (double)  -- current residual dot product
    */
    mov [rsp + 0], rcx         /* iters */
    mov [rsp + 8], r8          /* b */
    mov [rsp + 16], r9         /* x */

    mov rbx, rax               /* rbx = work (r array base) */
    mov [rsp + 24], rbx        /* r = work */

    lea rbp, [rax + r10*8]     /* p = work + n */
    mov [rsp + 32], rbp

    lea r11, [rbp + r10*8]     /* q = work + 2n */
    mov [rsp + 40], r11

    mov [rsp + 48], r10        /* n */

    /* ---- Step 1: q (temp) = A(x);  r = b - A(x);  p = r ---- */
    /* apply_A expects rbx=u(input), rbp=out ; r12,r13,r14 = nx,ny,nz already set */
    mov rbx, [rsp + 16]        /* u = x */
    mov rbp, [rsp + 40]        /* out = q (use q as scratch for A(x)) */
    call apply_A

    /* r = b - A(x)  (A(x) is in q) ; also accumulate rr = r.r */
    mov rdi, [rsp + 8]         /* b */
    mov rsi, [rsp + 40]        /* q (holds A(x)) */
    mov rdx, [rsp + 24]        /* r (dest) */
    mov rcx, [rsp + 48]        /* n */
    vxorpd ymm1, ymm1, ymm1    /* accumulator for rr, 4 doubles */
    xor rax, rax               /* index */
    mov r8, rcx
    and r8, -4                 /* n rounded down to multiple of 4 */
.init_vec_loop:
    cmp rax, r8
    jge .init_vec_done
    vmovupd ymm0, [rdi + rax*8]
    vsubpd ymm0, ymm0, [rsi + rax*8]
    vmovupd [rdx + rax*8], ymm0
    vfmadd231pd ymm1, ymm0, ymm0   /* ymm1 += ymm0*ymm0 */
    add rax, 4
    jmp .init_vec_loop
.init_vec_done:
    /* horizontal sum of ymm1 into xmm_rr */
    vextractf128 xmm2, ymm1, 1
    vaddpd xmm1, xmm1, xmm2
    vhaddpd xmm1, xmm1, xmm1
    /* scalar tail */
.init_scalar_loop:
    cmp rax, rcx
    jge .init_scalar_done
    vmovsd xmm0, qword ptr [rdi + rax*8]
    vsubsd xmm0, xmm0, qword ptr [rsi + rax*8]
    vmovsd qword ptr [rdx + rax*8], xmm0
    vmulsd xmm3, xmm0, xmm0
    vaddsd xmm1, xmm1, xmm3
    inc rax
    jmp .init_scalar_loop
.init_scalar_done:
    vmovsd qword ptr [rsp + 56], xmm1   /* rr */

    /* p = r : copy */
    mov rdi, [rsp + 24]       /* r */
    mov rsi, [rsp + 32]       /* p */
    mov rcx, [rsp + 48]       /* n */
    xor rax, rax
.copy_loop:
    cmp rax, rcx
    jge .copy_done
    vmovsd xmm0, qword ptr [rdi + rax*8]
    vmovsd qword ptr [rsi + rax*8], xmm0
    inc rax
    jmp .copy_loop
.copy_done:

    /* ---- Main iteration loop ---- */
    mov r15, [rsp + 0]        /* iters counter */
    xor r9, r9                 /* iteration index */
.iter_loop:
    cmp r9, r15
    jge .iter_done

    /* q = A(p) */
    mov rbx, [rsp + 32]        /* u = p */
    mov rbp, [rsp + 40]        /* out = q */
    call apply_A

    /* pq = p . q */
    mov rdi, [rsp + 32]        /* p */
    mov rsi, [rsp + 40]        /* q */
    mov rcx, [rsp + 48]        /* n */
    vxorpd ymm1, ymm1, ymm1
    xor rax, rax
    mov r8, rcx
    and r8, -4
.pq_vec_loop:
    cmp rax, r8
    jge .pq_vec_done
    vmovupd ymm0, [rdi + rax*8]
    vmovupd ymm2, [rsi + rax*8]
    vfmadd231pd ymm1, ymm0, ymm2
    add rax, 4
    jmp .pq_vec_loop
.pq_vec_done:
    vextractf128 xmm2, ymm1, 1
    vaddpd xmm1, xmm1, xmm2
    vhaddpd xmm1, xmm1, xmm1
.pq_scalar_loop:
    cmp rax, rcx
    jge .pq_scalar_done
    vmovsd xmm0, qword ptr [rdi + rax*8]
    vmovsd xmm2, qword ptr [rsi + rax*8]
    vmulsd xmm0, xmm0, xmm2
    vaddsd xmm1, xmm1, xmm0
    inc rax
    jmp .pq_scalar_loop
.pq_scalar_done:
    /* xmm1 = pq (scalar in low 64 bits) */

    /* alpha = rr / pq */
    vmovsd xmm2, qword ptr [rsp + 56]   /* rr */
    vdivsd xmm3, xmm2, xmm1              /* alpha = rr/pq */
    vmovsd qword ptr [rsp + 64 - 64], xmm3   /* placeholder, fix below */

    /* We need a stack slot for alpha; extend scratch area usage.
       Reuse unused bytes: we only used [rsp+0..63]; let's store alpha at
       a new location by extending stack frame. To keep things simple and
       correct, store alpha in xmm3 and keep it live across the next loops
       without spilling, since no apply_A call happens until next iteration
       and we don't clobber xmm3 in the following loops (we use xmm0..xmm2
       and ymm0..ymm2). We'll be careful not to use xmm3 elsewhere below
       until it's consumed. */

    /* x = x + alpha*p ; r = r - alpha*q ; also compute rr_new = r.r */
    mov rdi, [rsp + 16]       /* x */
    mov rsi, [rsp + 32]       /* p */
    mov rdx, [rsp + 24]       /* r */
    mov r8,  [rsp + 40]       /* q */
    mov rcx, [rsp + 48]       /* n */

    vbroadcastsd ymm4, xmm3    /* alpha broadcast to 4 lanes */
    vxorpd ymm1, ymm1, ymm1    /* rr_new accumulator */
    xor rax, rax
    mov r10, rcx
    and r10, -4
.update_vec_loop:
    cmp rax, r10
    jge .update_vec_done
    vmovupd ymm0, [rdi + rax*8]           /* x */
    vmovupd ymm2, [rsi + rax*8]           /* p */
    vfmadd231pd ymm0, ymm2, ymm4          /* x += alpha*p */
    vmovupd [rdi + rax*8], ymm0

    vmovupd ymm0, [rdx + rax*8]           /* r */
    vmovupd ymm2, [r8 + rax*8]            /* q */
    vfnmadd231pd ymm0, ymm2, ymm4         /* r -= alpha*q  => r = r - alpha*q */
    vmovupd [rdx + rax*8], ymm0
    vfmadd231pd ymm1, ymm0, ymm0          /* rr_new += r*r */

    add rax, 4
    jmp .update_vec_loop
.update_vec_done:
    vextractf128 xmm2, ymm1, 1
    vaddpd xmm1, xmm1, xmm2
    vhaddpd xmm1, xmm1, xmm1
.update_scalar_loop:
    cmp rax, rcx
    jge .update_scalar_done
    vmovsd xmm0, qword ptr [rdi + rax*8]      /* x */
    vmovsd xmm2, qword ptr [rsi + rax*8]      /* p */
    vfmadd231sd xmm0, xmm2, xmm3
    vmovsd qword ptr [rdi + rax*8], xmm0

    vmovsd xmm0, qword ptr [rdx + rax*8]      /* r */
    vmovsd xmm2, qword ptr [r8 + rax*8]       /* q */
    vfnmadd231sd xmm0, xmm2, xmm3
    vmovsd qword ptr [rdx + rax*8], xmm0
    vmulsd xmm5, xmm0, xmm0
    vaddsd xmm1, xmm1, xmm5
    inc rax
    jmp .update_scalar_loop
.update_scalar_done:
    /* xmm1 = rr_new */

    vmovsd xmm6, qword ptr [rsp + 56]   /* old rr */
    vdivsd xmm7, xmm1, xmm6              /* beta = rr_new/rr */
    vmovsd qword ptr [rsp + 56], xmm1    /* store rr = rr_new */

    /* p = r + beta*p */
    mov rdi, [rsp + 24]       /* r */
    mov rsi, [rsp + 32]       /* p */
    mov rcx, [rsp + 48]       /* n */
    vbroadcastsd ymm4, xmm7
    xor rax, rax
    mov r10, rcx
    and r10, -4
.p_vec_loop:
    cmp rax, r10
    jge .p_vec_done
    vmovupd ymm0, [rdi + rax*8]      /* r */
    vmovupd ymm2, [rsi + rax*8]      /* p */
    vfmadd231pd ymm0, ymm2, ymm4     /* r + beta*p */
    vmovupd [rsi + rax*8], ymm0
    add rax, 4
    jmp .p_vec_loop
.p_vec_done:
.p_scalar_loop:
    cmp rax, rcx
    jge .p_scalar_done
    vmovsd xmm0, qword ptr [rdi + rax*8]
    vmovsd xmm2, qword ptr [rsi + rax*8]
    vfmadd231sd xmm0, xmm2, xmm7
    vmovsd qword ptr [rsi + rax*8], xmm0
    inc rax
    jmp .p_scalar_loop
.p_scalar_done:

    inc r9
    jmp .iter_loop
.iter_done:

    /* return rr */
    vmovsd xmm0, qword ptr [rsp + 56]

    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

    .size cg, .-cg
