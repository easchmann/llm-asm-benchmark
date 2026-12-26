/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 calling convention:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters
 *   r8  = b,  r9  = x
 *   work is on the stack at [rbp+16] (after pushing return addr via call,
 *   and our own saved regs) -- we'll load it early into a callee-saved reg.
 */

    .text
    .globl cg
    .type cg, @function

/* Stack frame layout (locals), all referenced via rbp with negative offsets.
 * We keep most "global" values (nx,ny,nz,n,ptrs) in callee-saved registers:
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 *   r15 = n  (nx*ny*nz)
 *   rbx = iters
 *   r9 (saved to [rbp-8])  -- we'll keep x pointer in a spill slot, b in another
 * Actually we have plenty of callee saved regs: rbx,r12,r13,r14,r15,rbp.
 * Need to hold: nx,ny,nz,n,iters,b,x,r,p,q  = 10 values.
 * Use stack slots for some.
 */

cg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp
    /* reserve stack space for spills:
     * [rsp+0]  = b
     * [rsp+8]  = x
     * [rsp+16] = r ptr
     * [rsp+24] = p ptr
     * [rsp+32] = q ptr
     * [rsp+40] = iters
     * [rsp+48] = n (also r15)
     * [rsp+56] = scratch
     */

    mov     %rdi, %r12          /* nx */
    mov     %rsi, %r13          /* ny */
    mov     %rdx, %r14          /* nz */
    mov     %rcx, %rbx          /* iters */
    mov     %r8,  0(%rsp)       /* b */
    mov     %r9,  8(%rsp)       /* x */

    /* n = nx*ny*nz */
    mov     %r12, %r15
    imul    %r13, %r15
    imul    %r14, %r15

    /* work pointer is at stack: after our pushes and sub, original 7th arg.
     * Original stack (before our prologue) at function entry: [rsp_orig+8] = work? 
     * Actually args 1-6 are in regs, 7th arg (work) is on stack at [rsp_entry+8]
     * (rsp_entry is the rsp value at function entry, i.e., return address is at [rsp_entry]).
     * We pushed 6 regs (48 bytes) then sub 64 => total offset from current rsp:
     * current rsp = rsp_entry - 48 - 64 = rsp_entry - 112
     * so work is at [rsp_entry + 8] = [current_rsp + 112 + 8] = [rsp+120]
     */
    mov     120(%rsp), %rax     /* work */

    /* r = work, p = work+n, q = work+2n (in doubles, so byte offset n*8) */
    mov     %rax, 16(%rsp)      /* r */
    lea     (%rax, %r15, 8), %rcx
    mov     %rcx, 24(%rsp)      /* p */
    lea     (%rcx, %r15, 8), %rcx
    mov     %rcx, 32(%rsp)      /* q */

    mov     %rbx, 40(%rsp)      /* iters */
    mov     %r15, 48(%rsp)      /* n */

    /* apply(nx,ny,nz, x, q) */
    mov     8(%rsp), %rsi       /* u = x */
    mov     32(%rsp), %rdx      /* v = q */
    call    apply_fn

    /* for i in 0..n: r[i] = b[i]-q[i]; p[i]=r[i]; */
    mov     0(%rsp), %rdi       /* b */
    mov     32(%rsp), %rsi      /* q */
    mov     16(%rsp), %rdx      /* r */
    mov     24(%rsp), %rcx      /* p */
    mov     48(%rsp), %r8       /* n */
    xor     %r9, %r9
.init_loop:
    cmp     %r8, %r9
    jge     .init_done
    movsd   (%rdi, %r9, 8), %xmm0
    subsd   (%rsi, %r9, 8), %xmm0
    movsd   %xmm0, (%rdx, %r9, 8)
    movsd   %xmm0, (%rcx, %r9, 8)
    inc     %r9
    jmp     .init_loop
.init_done:

    /* rr = dot(n, r, r) */
    mov     16(%rsp), %rdi
    mov     16(%rsp), %rsi
    mov     48(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, 56(%rsp)     /* rr */

    mov     40(%rsp), %rbx      /* iters counter */
    xor     %r10, %r10          /* it = 0 */

.iter_loop:
    cmp     %rbx, %r10
    jge     .iter_done

    /* apply(nx,ny,nz, p, q) */
    mov     24(%rsp), %rsi
    mov     32(%rsp), %rdx
    call    apply_fn

    /* pq = dot(n, p, q) */
    mov     24(%rsp), %rdi
    mov     32(%rsp), %rsi
    mov     48(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, %xmm1        /* pq in xmm1 */

    movsd   56(%rsp), %xmm0     /* rr */
    divsd   %xmm1, %xmm0        /* alpha = rr / pq */
    movsd   %xmm0, 8+56(%rsp)   /* store alpha - but careful: need extra slot */

    /* We need an alpha slot; reuse stack beyond our 64 bytes is unsafe.
     * Let's store alpha in xmm reg only, keep it live across the update loop
     * by broadcasting into xmm2 (packed) for vector use, and keep scalar copy too.
     */
    movsd   %xmm0, %xmm2
    /* broadcast alpha to all lanes of ymm2 */
    vbroadcastsd %xmm2, %ymm2

    /* update loop: x[i]+=alpha*p[i]; r[i]-=alpha*q[i]; */
    mov     8(%rsp), %rdi        /* x */
    mov     24(%rsp), %rsi       /* p */
    mov     32(%rsp), %rdx       /* q */
    mov     16(%rsp), %rcx       /* r */
    mov     48(%rsp), %r8        /* n */
    xor     %r9, %r9

.upd_vec:
    mov     %r8, %rax
    sub     %r9, %rax
    cmp     $4, %rax
    jl      .upd_scalar
    vmovupd (%rsi, %r9, 8), %ymm3     /* p[i..i+3] */
    vmovupd (%rdi, %r9, 8), %ymm4     /* x[i..i+3] */
    vfmadd231pd %ymm3, %ymm2, %ymm4   /* x += alpha*p */
    vmovupd %ymm4, (%rdi, %r9, 8)
    vmovupd (%rdx, %r9, 8), %ymm5     /* q */
    vmovupd (%rcx, %r9, 8), %ymm6     /* r */
    vmulpd  %ymm2, %ymm5, %ymm7       /* alpha*q */
    vsubpd  %ymm7, %ymm6, %ymm6       /* r -= alpha*q */
    vmovupd %ymm6, (%rcx, %r9, 8)
    add     $4, %r9
    jmp     .upd_vec

.upd_scalar:
    cmp     %r8, %r9
    jge     .upd_done
    movsd   (%rsi, %r9, 8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   (%rdi, %r9, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi, %r9, 8)
    movsd   (%rdx, %r9, 8), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   (%rcx, %r9, 8), %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm6, (%rcx, %r9, 8)
    inc     %r9
    jmp     .upd_scalar
.upd_done:

    /* rr_new = dot(n, r, r) */
    mov     16(%rsp), %rdi
    mov     16(%rsp), %rsi
    mov     48(%rsp), %rdx
    call    dot_fn
    movsd   %xmm0, %xmm1        /* rr_new */

    movsd   56(%rsp), %xmm2     /* old rr */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3        /* beta = rr_new / rr */
    movsd   %xmm1, 56(%rsp)     /* rr = rr_new */

    vbroadcastsd %xmm3, %ymm2   /* beta broadcast */
    movsd   %xmm3, %xmm0        /* scalar beta for tail */

    /* p[i] = r[i] + beta*p[i] */
    mov     16(%rsp), %rdi       /* r */
    mov     24(%rsp), %rsi       /* p */
    mov     48(%rsp), %r8        /* n */
    xor     %r9, %r9
.p_vec:
    mov     %r8, %rax
    sub     %r9, %rax
    cmp     $4, %rax
    jl      .p_scalar
    vmovupd (%rsi, %r9, 8), %ymm3
    vmovupd (%rdi, %r9, 8), %ymm4
    vfmadd231pd %ymm3, %ymm2, %ymm4   /* r + beta*p -> ymm4 */
    vmovupd %ymm4, (%rsi, %r9, 8)
    add     $4, %r9
    jmp     .p_vec
.p_scalar:
    cmp     %r8, %r9
    jge     .p_done
    movsd   (%rsi, %r9, 8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   (%rdi, %r9, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rsi, %r9, 8)
    inc     %r9
    jmp     .p_scalar
.p_done:

    inc     %r10
    jmp     .iter_loop

.iter_done:
    movsd   56(%rsp), %xmm0      /* return rr */

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size cg, .-cg


/* --------------------------------------------------------------------
 * static void apply(long nx, long ny, long nz, const double *u, double *v)
 * Called internally only. Uses: nx=r12, ny=r13, nz=r14 (callee-saved, set by cg).
 * Args passed: rsi = u, rdx = v
 * This is a local helper; not exported.
 * -------------------------------------------------------------------- */
    .type apply_fn, @function
apply_fn:
    /* Save regs we use that are caller-expected to survive (we use r8-r11, rax,rcx) */
    push    %rbx
    push    %rbp

    mov     %rsi, %rbp           /* u */
    mov     %rdx, %rbx           /* v */

    mov     %r13, %rax
    imul    %r14, %rax           /* ny*nz */
    mov     %rax, %r8            /* stride_i = ny*nz (bytes will be *8) */
    mov     %r14, %r9            /* stride_j = nz */

    xor     %r10, %r10           /* i */
.apply_i:
    cmp     %r12, %r10
    jge     .apply_i_done

    xor     %r11, %r11           /* j */
.apply_j:
    cmp     %r13, %r11
    jge     .apply_j_done

    /* base c for (i,j,0) = (i*ny+j)*nz */
    mov     %r10, %rax
    imul    %r13, %rax
    add     %r11, %rax
    imul    %r14, %rax           /* c0 = (i*ny+j)*nz */

    xor     %rcx, %rcx           /* k */
.apply_k:
    cmp     %r14, %rcx
    jge     .apply_k_done

    lea     (%rax, %rcx), %rdx   /* c = c0 + k */

    movsd   (%rbp, %rdx, 8), %xmm0
    movsd   .six(%rip), %xmm1
    mulsd   %xmm0, %xmm1         /* s = 6*u[c] */

    /* i>0 */
    test    %r10, %r10
    jz      .skip_im
    mov     %rdx, %rsi
    sub     %r8, %rsi
    movsd   (%rbp, %rsi, 8), %xmm2
    subsd   %xmm2, %xmm1
.skip_im:
    /* i < nx-1 */
    mov     %r12, %rsi
    dec     %rsi
    cmp     %rsi, %r10
    jge     .skip_ip
    mov     %rdx, %rsi
    add     %r8, %rsi
    movsd   (%rbp, %rsi, 8), %xmm2
    subsd   %xmm2, %xmm1
.skip_ip:
    /* j>0 */
    test    %r11, %r11
    jz      .skip_jm
    mov     %rdx, %rsi
    sub     %r9, %rsi
    movsd   (%rbp, %rsi, 8), %xmm2
    subsd   %xmm2, %xmm1
.skip_jm:
    /* j < ny-1 */
    mov     %r13, %rsi
    dec     %rsi
    cmp     %rsi, %r11
    jge     .skip_jp
    mov     %rdx, %rsi
    add     %r9, %rsi
    movsd   (%rbp, %rsi, 8), %xmm2
    subsd   %xmm2, %xmm1
.skip_jp:
    /* k>0 */
    test    %rcx, %rcx
    jz      .skip_km
    mov     %rdx, %rsi
    dec     %rsi
    movsd   (%rbp, %rsi, 8), %xmm2
    subsd   %xmm2, %xmm1
.skip_km:
    /* k < nz-1 */
    mov     %r14, %rsi
    dec     %rsi
    cmp     %rsi, %rcx
    jge     .skip_kp
    mov     %rdx, %rsi
    inc     %rsi
    movsd   (%rbp, %rsi, 8), %xmm2
    subsd   %xmm2, %xmm1
.skip_kp:

    movsd   %xmm1, (%rbx, %rdx, 8)

    inc     %rcx
    jmp     .apply_k
.apply_k_done:

    inc     %r11
    jmp     .apply_j
.apply_j_done:

    inc     %r10
    jmp     .apply_i
.apply_i_done:

    pop     %rbp
    pop     %rbx
    ret
    .size apply_fn, .-apply_fn


/* --------------------------------------------------------------------
 * static double dot(long n, const double *a, const double *b)
 * Args: rdi=n, rsi=a, rdx=b  -> returns xmm0
 * -------------------------------------------------------------------- */
    .type dot_fn, @function
dot_fn:
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator */
    xor     %rcx, %rcx            /* i */

    mov     %rdi, %rax
    and     $-4, %rax              /* n rounded down to multiple of 4 */

.dot_vec:
    cmp     %rax, %rcx
    jge     .dot_vec_done
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add     $4, %rcx
    jmp     .dot_vec
.dot_vec_done:

    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.dot_scalar:
    cmp     %rdi, %rcx
    jge     .dot_done
    movsd   (%rsi, %rcx, 8), %xmm1
    mulsd   (%rdx, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .dot_scalar
.dot_done:
    vzeroupper
    ret
    .size dot_fn, .-dot_fn

    .section .rodata
    .align 8
.six:
    .quad 0x4018000000000000   /* 6.0 */
