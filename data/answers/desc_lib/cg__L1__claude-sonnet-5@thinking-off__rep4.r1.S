/* cg.S - Conjugate Gradient solver for 3D Poisson-like stencil
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 calling convention:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters
 *   r8  = b,  r9  = x, [rsp+8] = work  (at entry, before any push)
 *
 * work layout: r (n doubles), p (n doubles), q (n doubles)
 *
 * A(u)[i,j,k] = 6*u[i,j,k] - sum of up to 6 neighbours (clipped at boundary)
 */

.text
.globl cg
.type cg, @function

/*
 * Stack frame for cg (after prologue):
 *   push rbx, rbp, r12, r13, r14, r15  (6 pushes = 48 bytes)
 *   sub $96, %rsp
 * Total added to rsp: 144 bytes.
 * Entry rsp (before pushes) = current_rsp + 144.
 * work arg (7th, on stack) was at [entry_rsp + 8] = [current_rsp + 152].
 *
 * Local stack (relative to our rsp after prologue):
 *   0:  r_ptr  (work)
 *   8:  p_ptr  (work + n)
 *   16: q_ptr  (work + 2n)
 *   24: nx
 *   32: ny
 *   40: nz
 *   48: n
 *   56: x_ptr
 *   64: b_ptr
 *   72: alpha/beta (double)
 *   80: rr (double)
 *   88: scratch (double)
 *
 * Helper functions (dotprod, apply_A) are called via `call`, which pushes
 * an 8-byte return address, so when they read cg's frame via %rsp they
 * must add 8 to the offsets above.
 */

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp

    mov     152(%rsp), %rax   /* work pointer */

    mov     %rdi, %r12        /* nx */
    mov     %rsi, %r13        /* ny */
    mov     %rdx, %r14        /* nz */
    mov     %rcx, %r15        /* iters */
    mov     %r8,  %r10        /* b */
    mov     %r9,  %rbp        /* x */

    /* n = nx*ny*nz */
    mov     %r12, %rbx
    imul    %r13, %rbx
    imul    %r14, %rbx

    mov     %r12, 24(%rsp)
    mov     %r13, 32(%rsp)
    mov     %r14, 40(%rsp)
    mov     %rbx, 48(%rsp)
    mov     %rbp, 56(%rsp)
    mov     %r10, 64(%rsp)

    /* work pointers */
    mov     %rax, 0(%rsp)     /* r */
    lea     (%rax, %rbx, 8), %rcx
    mov     %rcx, 8(%rsp)     /* p */
    lea     (%rcx, %rbx, 8), %rcx
    mov     %rcx, 16(%rsp)    /* q */

    /* ---- Step 1: q (used as temp) = A(x); r = b - A(x); p = r ---- */
    mov     56(%rsp), %rdi    /* u = x */
    mov     16(%rsp), %rsi    /* out = q (temp storage) */
    call    apply_A

    /* r = b - q ; p = r */
    mov     64(%rsp), %rax    /* b */
    mov     16(%rsp), %rcx    /* q (A(x)) */
    mov     0(%rsp), %rdx     /* r */
    mov     8(%rsp), %r8      /* p */
    mov     48(%rsp), %r9     /* n */
    xor     %r11, %r11
.sub_init_loop:
    cmp     %r9, %r11
    jge     .sub_init_done
    movsd   (%rax, %r11, 8), %xmm0
    movsd   (%rcx, %r11, 8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx, %r11, 8)
    movsd   %xmm0, (%r8, %r11, 8)
    inc     %r11
    jmp     .sub_init_loop
.sub_init_done:

    /* rr = r.r */
    mov     0(%rsp), %rdi
    mov     0(%rsp), %rsi
    call    dotprod
    movsd   %xmm0, 80(%rsp)   /* rr */

    /* main loop */
.iter_loop:
    cmp     $0, %r15
    jle     .iter_done

    /* q = A(p) */
    mov     8(%rsp), %rdi
    mov     16(%rsp), %rsi
    call    apply_A

    /* pq = p.q */
    mov     8(%rsp), %rdi
    mov     16(%rsp), %rsi
    call    dotprod
    movsd   %xmm0, 88(%rsp)   /* pq */

    /* alpha = rr / pq */
    movsd   80(%rsp), %xmm0
    movsd   88(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 72(%rsp)   /* alpha */

    /* x = x + alpha*p ; r = r - alpha*q */
    mov     56(%rsp), %rax    /* x */
    mov     8(%rsp), %rcx     /* p */
    mov     0(%rsp), %rdx     /* r */
    mov     16(%rsp), %r8     /* q */
    mov     48(%rsp), %r9     /* n */
    movsd   72(%rsp), %xmm2   /* alpha scalar */
    vbroadcastsd %xmm2, %ymm2
    xor     %r11, %r11

    mov     %r9, %r10
    and     $-4, %r10         /* vector count rounded down to mult of 4 */
.update_vec_loop:
    cmp     %r10, %r11
    jge     .update_tail
    vmovupd (%rax, %r11, 8), %ymm0
    vmovupd (%rcx, %r11, 8), %ymm1
    vmovupd (%rdx, %r11, 8), %ymm3
    vmovupd (%r8, %r11, 8), %ymm4
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* x = x + alpha*p */
    vfnmadd231pd %ymm4, %ymm2, %ymm3  /* r = r - alpha*q */
    vmovupd %ymm0, (%rax, %r11, 8)
    vmovupd %ymm3, (%rdx, %r11, 8)
    add     $4, %r11
    jmp     .update_vec_loop
.update_tail:
    cmp     %r9, %r11
    jge     .update_done
    movsd   (%rax, %r11, 8), %xmm0
    movsd   (%rcx, %r11, 8), %xmm1
    movsd   (%rdx, %r11, 8), %xmm3
    movsd   (%r8, %r11, 8), %xmm4
    movsd   72(%rsp), %xmm5
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax, %r11, 8)
    movsd   72(%rsp), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm3
    movsd   %xmm3, (%rdx, %r11, 8)
    inc     %r11
    jmp     .update_tail
.update_done:
    vzeroupper

    /* rr_new = r.r */
    mov     0(%rsp), %rdi
    mov     0(%rsp), %rsi
    call    dotprod
    movsd   %xmm0, 88(%rsp)   /* rr_new */

    /* beta = rr_new / rr */
    movsd   88(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 72(%rsp)  /* reuse as beta */

    /* p = r + beta*p */
    mov     0(%rsp), %rax
    mov     8(%rsp), %rcx
    mov     48(%rsp), %r9
    movsd   72(%rsp), %xmm2
    vbroadcastsd %xmm2, %ymm2
    xor     %r11, %r11
    mov     %r9, %r10
    and     $-4, %r10
.p_vec_loop:
    cmp     %r10, %r11
    jge     .p_tail
    vmovupd (%rax, %r11, 8), %ymm0
    vmovupd (%rcx, %r11, 8), %ymm1
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%rcx, %r11, 8)
    add     $4, %r11
    jmp     .p_vec_loop
.p_tail:
    cmp     %r9, %r11
    jge     .p_done
    movsd   (%rax, %r11, 8), %xmm0
    movsd   (%rcx, %r11, 8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx, %r11, 8)
    inc     %r11
    jmp     .p_tail
.p_done:
    vzeroupper

    /* rr = rr_new */
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)

    dec     %r15
    jmp     .iter_loop

.iter_done:
    movsd   80(%rsp), %xmm0

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/*
 * dotprod: rdi = u ptr, rsi = v ptr
 * reads n from cg's frame: at call time, return address is pushed,
 * so cg's offset 48 becomes 48+8=56 from dotprod's rsp.
 * returns xmm0 = sum(u[i]*v[i])
 */
dotprod:
    mov     56(%rsp), %rcx    /* n */
    xor     %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rcx, %rdx
    and     $-4, %rdx
.dp_vec:
    cmp     %rdx, %rax
    jge     .dp_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%rsi, %rax, 8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add     $4, %rax
    jmp     .dp_vec
.dp_tail:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper
.dp_scalar:
    cmp     %rcx, %rax
    jge     .dp_ret
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%rsi, %rax, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .dp_scalar
.dp_ret:
    ret

/*
 * apply_A: rdi = u ptr (input), rsi = out ptr (output)
 * computes out[i,j,k] = 6*u[i,j,k] - sum of in-range neighbours
 * Uses nx,ny,nz from cg's frame at offsets 24/32/40, shifted by +8
 * because of the pushed return address: 32/40/48.
 *
 * Registers used inside:
 *   r8  = nx
 *   r9  = ny
 *   r10 = nz
 *   r11 = i
 *   rbx = j
 *   rcx = k
 *   rax = idx (center), also scratch
 *   rdx = scratch for neighbour index computation
 *   r14 = saved u ptr (rdi)
 *   r15 = saved out ptr (rsi)
 *   r12, r13 = extra scratch (saved/restored)
 *
 * apply_A is only called from cg, which uses r12-r15, rbx, rbp as its
 * own locals; we must preserve those across apply_A since cg resumes
 * using them after the call. We push/pop everything we clobber.
 */
apply_A:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* now return address + 5*8 = 48 bytes pushed beyond dotprod-style;
       cg's frame offset 24 is now at 24+8(ret)+40(pushes) = 72 */
    mov     72(%rsp), %r8    /* nx */
    mov     80(%rsp), %r9    /* ny */
    mov     88(%rsp), %r10   /* nz */

    mov     %rdi, %r14       /* u ptr */
    mov     %rsi, %r15       /* out ptr */

    xor     %r11, %r11       /* i */
.A_i_loop:
    cmp     %r8, %r11
    jge     .A_i_done

    xor     %rbx, %rbx       /* j */
.A_j_loop:
    cmp     %r9, %rbx
    jge     .A_j_done

    xor     %rcx, %rcx       /* k */
.A_k_loop:
    cmp     %r10, %rcx
    jge     .A_k_done

    /* idx = (i*ny + j)*nz + k */
    mov     %r11, %rax
    imul    %r9, %rax
    add     %rbx, %rax
    imul    %r10, %rax
    add     %rcx, %rax

    movsd   (%r14, %rax, 8), %xmm0
    mov     $6, %r12d
    cvtsi2sd %r12d, %xmm2
    mulsd   %xmm2, %xmm0      /* xmm0 = 6*u[center] */

    /* i-1 */
    cmp     $0, %r11
    je      .A_no_im1
    mov     %r11, %rdx
    dec     %rdx
    imul    %r9, %rdx
    add     %rbx, %rdx
    imul    %r10, %rdx
    add     %rcx, %rdx
    movsd   (%r14, %rdx, 8), %xmm3
    subsd   %xmm3, %xmm0
.A_no_im1:

    /* i+1 */
    mov     %r11, %rdx
    inc     %rdx
    cmp     %r8, %rdx
    jge     .A_no_ip1
    imul    %r9, %rdx
    add     %rbx, %rdx
    imul    %r10, %rdx
    add     %rcx, %rdx
    movsd   (%r14, %rdx, 8), %xmm3
    subsd   %xmm3, %xmm0
.A_no_ip1:

    /* j-1 */
    cmp     $0, %rbx
    je      .A_no_jm1
    mov     %r11, %rdx
    imul    %r9, %rdx
    mov     %rbx, %r13
    dec     %r13
    add     %r13, %rdx
    imul    %r10, %rdx
    add     %rcx, %rdx
    movsd   (%r14, %rdx, 8), %xmm3
    subsd   %xmm3, %xmm0
.A_no_jm1:

    /* j+1 */
    mov     %rbx, %r13
    inc     %r13
    cmp     %r9, %r13
    jge     .A_no_jp1
    mov     %r11, %rdx
    imul    %r9, %rdx
    add     %r13, %rdx
    imul    %r10, %rdx
    add     %rcx, %rdx
    movsd   (%r14, %rdx, 8), %xmm3
    subsd   %xmm3, %xmm0
.A_no_jp1:

    /* k-1 */
    cmp     $0, %rcx
    je      .A_no_km1
    mov     %rax, %rdx
    dec     %rdx
    movsd   (%r14, %rdx, 8), %xmm3
    subsd   %xmm3, %xmm0
.A_no_km1:

    /* k+1 */
    mov     %rcx, %r13
    inc     %r13
    cmp     %r10, %r13
    jge     .A_no_kp1
    mov     %rax, %rdx
    inc     %rdx
    movsd   (%r14, %rdx, 8), %xmm3
    subsd   %xmm3, %xmm0
.A_no_kp1:

    movsd   %xmm0, (%r15, %rax, 8)

    inc     %rcx
    jmp     .A_k_loop
.A_k_done:

    inc     %rbx
    jmp     .A_j_loop
.A_j_done:

    inc     %r11
    jmp     .A_i_loop
.A_i_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
