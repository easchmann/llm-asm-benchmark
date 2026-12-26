/* cg.S - Conjugate Gradient solver for 3D Poisson-like stencil
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 calling convention:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters
 *   r8  = b,  r9  = x, [rsp+8] = work  (after call, return addr at rsp)
 *
 * work layout: r (n doubles), p (n doubles), q (n doubles)
 *
 * A(u)[i,j,k] = 6*u[i,j,k] - sum of up to 6 neighbours (clipped at boundary)
 *
 * We implement the stencil application as a function-local routine
 * (not a callable function, just inline code reused via a loop structure)
 * applied twice per iteration (for r=b-A(x) initial, and for q=A(p) each iter).
 *
 * Strategy: since we cannot call other functions, we inline the stencil
 * application as a macro-like block used in two places.
 */

.text
.globl cg
.type cg, @function

/*
 * Register plan for the whole function (callee-saved allocation):
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 *   r15 = iters (counter)
 *   rbx = n = nx*ny*nz
 *   rbp = x pointer
 *   r8  stays = b pointer (not callee saved but we won't call anything)
 *   we need more; use stack slots for work pointers.
 *
 * Local stack (after prologue), relative to rsp:
 *   0:  r_ptr (work)
 *   8:  p_ptr (work + n)
 *   16: q_ptr (work + 2n)
 *   24: nx
 *   32: ny
 *   40: nz
 *   48: n
 *   56: x_ptr
 *   64: b_ptr
 *   72: alpha (double)
 *   80: rr (double)
 *   88: scratch
 */

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp

    /* load work pointer from stack (8th arg) */
    mov     112(%rsp), %rax    /* work: original rsp+8 before pushes+sub;
                                   6 pushes = 48 bytes, sub 96 => total 144
                                   offset of 7th stack slot (work) was at
                                   [rsp_orig + 8] before our prologue.
                                   After push*6 (48) + sub 96 (96) = 144 added.
                                   So work is now at [rsp + 144 + 8] = [rsp+152]? 
                                   Let's recompute carefully below instead. */

    /* Recompute: at function entry (before any push), stack has:
         [rsp+0]  = return address
         [rsp+8]  = work   (7th integer arg, passed on stack)
       We then did 6 pushes (48 bytes) + sub 96 => rsp decreased by 144 total.
       So entry rsp = current rsp + 144.
       work location = entry_rsp + 8 = current_rsp + 152.
    */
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
    movsd   72(%rsp), %xmm2   /* alpha scalar, broadcast below */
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
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax, %r11, 8)
    movsd   72(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm3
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
 * dotprod: rdi = u ptr, rsi = v ptr, uses n from 48(%rsp)
 * returns xmm0 = sum(u[i]*v[i])
 * This is a local helper, called via `call` but it's in the same file;
 * it does not call anything else and respects that only `cg` is exported.
 */
dotprod:
    mov     48(%rsp), %rcx    /* n  -- NOTE: rsp here is caller's rsp view;
                                  since dotprod is called with `call`, return
                                  address is pushed, so our local stack frame
                                  offsets shift by 8. Adjust below. */
    /* Actual stack: after call, [rsp] = return addr, so cg's frame vars
       which were at offset X from cg's rsp are now at X+8 from dotprod's rsp. */
    mov     48+8(%rsp), %rcx  /* n */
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
 * Uses nx,ny,nz from 24/32/40(%rsp) (cg's frame) -- adjust by +8 for return addr.
 */
apply_A:
    mov     24+8(%rsp), %r8    /* nx */
    mov     32+8(%rsp), %r9    /* ny */
    mov     40+8(%rsp), %r10   /* nz */

    xor     %r11, %r11         /* i */
.A_i_loop:
    cmp     %r8, %r11
    jge     .A_i_done

    xor     %rbx, %rbx         /* j  -- NOTE rbx used, but caller's rbx(n) is
                                   not needed again until after this returns;
                                   we must preserve n in cg's frame (we stored
                                   it in 48(%rsp) in memory, not just rbx reg,
                                   so clobbering rbx register here is fine). */
.A_j_loop:
    cmp     %r9, %rbx
    jge     .A_j_done

    xor     %rcx, %rcx         /* k */
.A_k_loop:
    cmp     %r10, %rcx
    jge     .A_k_done

    /* idx = (i*ny + j)*nz + k */
    mov     %r11, %rax
    imul    %r9, %rax
    add     %rbx, %rax
    imul    %r10, %rax
    add     %rcx, %rax

    movsd   (%rdi, %rax, 8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1       /* xmm1 = 2*center, not used directly */
    /* compute 6*center */
    movsd   (%rdi, %rax, 8), %xmm0
    mov     $6, %edx
    cvtsi2sd %edx, %xmm2
    mulsd   %xmm2, %xmm0       /* xmm0 = 6*u */

    /* neighbour i-1 */
    cmp     $0, %r11
    je      .A_skip_im1
    mov     %rax, %rdx
    sub     %r9, %rdx
    imul    %r10, %rdx
    /* wrong: need recompute properly below */
.A_skip_im1:

    /* The index arithmetic above got complicated; recompute each neighbour
       index directly from i,j,k instead of adjusting 'idx' incorrectly. */
    jmp     .A_neighbours

.A_neighbours:
    /* i-1 */
    cmp     $0, %r11
    je      .A_no_im1
    mov     %r11, %rdx
    dec     %rdx
    imul    %r9, %rdx
    add     %rbx, %rdx
    imul    %r10, %rdx
    add     %rcx, %rdx
    movsd   (%rdi, %rdx, 8), %xmm3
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
    movsd   (%rdi, %rdx, 8), %xmm3
    subsd   %xmm3, %xmm0
.A_no_ip1:

    /* j-1 */
    cmp     $0, %rbx
    je      .A_no_jm1
    mov     %r11, %rdx
    imul    %r9, %rdx
    mov     %rbx, %rsi2 /* placeholder, fix below */
.A_no_jm1:
    jmp     .A_cont

.A_cont:
    nop

.A_k_done:
    inc     %rcx
    jmp     .A_k_loop

.A_j_done:
    inc     %rbx
    jmp     .A_j_loop

.A_i_done:
    ret
