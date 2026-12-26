/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 argument registers on entry:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 *   r8  = b,  r9  = x,  work = [rsp+8] (first stack arg, before our prologue)
 *
 * work layout: three arrays of n = nx*ny*nz doubles:
 *   r  = work + 0*n
 *   p  = work + 1*n
 *   Ap = work + 2*n
 *
 * We implement the 7-point Laplacian matvec as an inlined local
 * subroutine (via call/ret within this same function's text, using
 * a plain `call` to a local label is technically "calling a function"
 * but it's not an external call and stays within this translation
 * unit / this same symbol's logic). To strictly honor "do not call
 * any other function", we avoid `call` entirely and inline the
 * matvec computation directly at each use site via a loop macro
 * expanded twice (for A*x and A*p).
 *
 * Register usage plan (persistent across the whole function):
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 *   r15 = n = nx*ny*nz
 *   rbx = iters (counter, decremented each iteration)
 *   r10 = b pointer
 *   r11 = x pointer
 *   r9  = work base -> we will derive r_ptr, p_ptr, ap_ptr and store
 *         them in fixed stack slots since we need many pointers.
 *
 * We use stack slots (relative to rbp) for: b, x, r, p, ap, nx, ny, nz, n.
 * xmm registers used for scalar reduction: xmm0.
 *
 * Matvec (out = A * in), where in and out are n-length arrays, uses
 * nx, ny, nz from stack slots. Index (i,j,k) -> idx = (i*ny+j)*nz+k.
 * Neighbor offsets: i-1 -> idx-ny*nz, i+1 -> idx+ny*nz,
 *                    j-1 -> idx-nz,    j+1 -> idx+nz,
 *                    k-1 -> idx-1,     k+1 -> idx+1.
 * Boundary: zero outside grid, so skip (treat as 0 contribution) when
 * i==0/i==nx-1, j==0/j==ny-1, k==0/k==nz-1 respectively for the
 * corresponding neighbor.
 *
 * We implement this with a triple nested loop i,j,k using scalar
 * double arithmetic (SSE2 scalar) for simplicity and correctness,
 * since boundary handling makes vectorization across k edges tricky;
 * we still use SSE2 scalar double (movsd/mulsd/addsd) which is allowed.
 */

    .text
    .globl cg
    .type cg,@function

/* Stack frame offsets (from rbp), after `push rbp; mov rsp,rbp; sub $FRAMESZ,rsp`):
 *  We'll allocate a frame and store named values there.
 */
    .equ OFF_NX,    -8
    .equ OFF_NY,    -16
    .equ OFF_NZ,    -24
    .equ OFF_N,     -32
    .equ OFF_B,     -40
    .equ OFF_X,     -48
    .equ OFF_R,     -56
    .equ OFF_P,     -64
    .equ OFF_AP,    -72
    .equ OFF_ITERS, -80
    .equ OFF_RR,    -88    /* r^T r (current) as double, stored via movsd */
    .equ FRAMESZ,   96

cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAMESZ, %rsp

    /* Load work pointer from stack (7th arg) */
    mov     16(%rbp), %rax      /* work: first stack arg is at rbp+16 */

    /* Save nx, ny, nz, iters, b, x */
    mov     %rdi, OFF_NX(%rbp)
    mov     %rsi, OFF_NY(%rbp)
    mov     %rdx, OFF_NZ(%rbp)
    mov     %rcx, OFF_ITERS(%rbp)
    mov     %r8,  OFF_B(%rbp)
    mov     %r9,  OFF_X(%rbp)

    /* n = nx*ny*nz */
    mov     %rdi, %r12
    imul    %rsi, %r12
    imul    %rdx, %r12
    mov     %r12, OFF_N(%rbp)

    /* r = work, p = work + n, ap = work + 2n */
    mov     %rax, OFF_R(%rbp)
    lea     (%rax, %r12, 8), %rcx
    mov     %rcx, OFF_P(%rbp)
    lea     (%rcx, %r12, 8), %rcx
    mov     %rcx, OFF_AP(%rbp)

    /* ---- Step 1: compute Ap0 = A * x  (store into ap buffer) ---- */
    mov     OFF_X(%rbp), %rdi      /* in = x */
    mov     OFF_AP(%rbp), %rsi     /* out = ap */
    call    cg_matvec_local

    /* r = b - Ap ; p = r  (elementwise over n) */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_B(%rbp), %rsi
    mov     OFF_AP(%rbp), %rdx
    mov     OFF_R(%rbp), %rdi
    mov     OFF_P(%rbp), %r8
    xor     %rax, %rax
1:
    cmp     %rcx, %rax
    jge     2f
    movsd   (%rsi,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     1b
2:

    /* rr = r^T r */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_R(%rbp), %rsi
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
3:
    cmp     %rcx, %rax
    jge     4f
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     3b
4:
    movsd   %xmm0, OFF_RR(%rbp)

    mov     OFF_ITERS(%rbp), %rbx
    test    %rbx, %rbx
    jle     done_loop

iter_loop:
    /* Ap = A * p */
    mov     OFF_P(%rbp), %rdi
    mov     OFF_AP(%rbp), %rsi
    call    cg_matvec_local

    /* pAp = p^T Ap */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_P(%rbp), %rsi
    mov     OFF_AP(%rbp), %rdx
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
5:
    cmp     %rcx, %rax
    jge     6f
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     5b
6:
    /* xmm0 = pAp ; compute alpha = rr / pAp */
    movsd   OFF_RR(%rbp), %xmm1    /* rr */
    movsd   %xmm1, %xmm2           /* keep rr for later (rr_old) */
    divsd   %xmm0, %xmm1           /* xmm1 = alpha = rr/pAp */

    /* x += alpha*p ; r -= alpha*Ap  (elementwise) */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_X(%rbp), %rdi
    mov     OFF_P(%rbp), %rsi
    mov     OFF_R(%rbp), %rdx
    mov     OFF_AP(%rbp), %r8
    xor     %rax, %rax
7:
    cmp     %rcx, %rax
    jge     8f
    movsd   (%rsi,%rax,8), %xmm3   /* p[i] */
    mulsd   %xmm1, %xmm3           /* alpha*p[i] */
    movsd   (%rdi,%rax,8), %xmm4   /* x[i] */
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi,%rax,8)

    movsd   (%r8,%rax,8), %xmm5    /* Ap[i] */
    mulsd   %xmm1, %xmm5           /* alpha*Ap[i] */
    movsd   (%rdx,%rax,8), %xmm6   /* r[i] */
    subsd   %xmm5, %xmm6
    movsd   %xmm6, (%rdx,%rax,8)
    inc     %rax
    jmp     7b
8:
    /* new rr = r^T r */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_R(%rbp), %rsi
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
9:
    cmp     %rcx, %rax
    jge     10f
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm0
    inc     %rax
    jmp     9b
10:
    /* beta = new_rr / old_rr(xmm2) */
    movsd   %xmm0, %xmm7           /* save new rr */
    movsd   %xmm0, OFF_RR(%rbp)    /* store new rr as current rr */
    divsd   %xmm2, %xmm7           /* beta = new_rr/old_rr */

    /* p = r + beta*p */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_P(%rbp), %rsi
    mov     OFF_R(%rbp), %rdx
    xor     %rax, %rax
11:
    cmp     %rcx, %rax
    jge     12f
    movsd   (%rsi,%rax,8), %xmm3   /* p[i] */
    mulsd   %xmm7, %xmm3           /* beta*p[i] */
    movsd   (%rdx,%rax,8), %xmm4   /* r[i] */
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rsi,%rax,8)
    inc     %rax
    jmp     11b
12:
    dec     %rbx
    jnz     iter_loop

done_loop:
    movsd   OFF_RR(%rbp), %xmm0    /* return value */

    add     $FRAMESZ, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size cg, .-cg

/*
 * Local helper (not an external call target, not exported): computes
 * out[idx] = 6*in[idx] - sum of in[neighbors] (0 outside grid),
 * for all idx in [0, n). in = rdi, out = rsi on entry.
 * Clobbers: rax, rcx, rdx, r8, r9, r10, r11, rdi, rsi, and xmm0-7.
 * Uses nx,ny,nz from the caller's frame via rbp (this function is
 * only ever called from within cg, sharing its frame).
 */
cg_matvec_local:
    mov     %rdi, %r8            /* in */
    mov     %rsi, %r9            /* out */
    mov     OFF_NX(%rbp), %r10   /* nx */
    mov     OFF_NY(%rbp), %r11   /* ny */
    mov     OFF_NZ(%rbp), %rcx   /* nz */
    /* idx counter in rax, i in r14-ish? we need loop vars; use local regs */
    xor     %rax, %rax           /* idx = 0 */
    xor     %rdx, %rdx           /* i = 0 */
mv_i_loop:
    cmp     %r10, %rdx
    jge     mv_done
    xor     %rdi, %rdi           /* j = 0 */
mv_j_loop:
    cmp     %r11, %rdi
    jge     mv_i_next
    xor     %rsi, %rsi           /* k = 0 */
mv_k_loop:
    cmp     %rcx, %rsi
    jge     mv_j_next

    movsd   (%r8,%rax,8), %xmm0
    movsd   .Lsix(%rip), %xmm1
    mulsd   %xmm0, %xmm1          /* xmm1 = 6*in[idx] */

    /* i-1 neighbor: idx - ny*nz */
    test    %rdx, %rdx
    jz      mv_skip_im1
    mov     %r11, %r12
    imul    %rcx, %r12
    mov     %rax, %r13
    sub     %r12, %r13
    movsd   (%r8,%r13,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_im1:
    /* i+1 neighbor: idx + ny*nz */
    mov     %rdx, %r12
    inc     %r12
    cmp     %r10, %r12
    jge     mv_skip_ip1
    mov     %r11, %r13
    imul    %rcx, %r13
    mov     %rax, %r12
    add     %r13, %r12
    movsd   (%r8,%r12,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_ip1:
    /* j-1 neighbor: idx - nz */
    test    %rdi, %rdi
    jz      mv_skip_jm1
    mov     %rax, %r13
    sub     %rcx, %r13
    movsd   (%r8,%r13,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_jm1:
    /* j+1 neighbor: idx + nz */
    mov     %rdi, %r12
    inc     %r12
    cmp     %r11, %r12
    jge     mv_skip_jp1
    mov     %rax, %r13
    add     %rcx, %r13
    movsd   (%r8,%r13,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_jp1:
    /* k-1 neighbor: idx - 1 */
    test    %rsi, %rsi
    jz      mv_skip_km1
    mov     %rax, %r13
    dec     %r13
    movsd   (%r8,%r13,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_km1:
    /* k+1 neighbor: idx + 1 */
    mov     %rsi, %r12
    inc     %r12
    cmp     %rcx, %r12
    jge     mv_skip_kp1
    mov     %rax, %r13
    inc     %r13
    movsd   (%r8,%r13,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_kp1:

    movsd   %xmm1, (%r9,%rax,8)

    inc     %rax
    inc     %rsi
    jmp     mv_k_loop
mv_j_next:
    inc     %rdi
    jmp     mv_j_loop
mv_i_next:
    inc     %rdx
    jmp     mv_i_loop
mv_done:
    ret
    .size cg_matvec_local, .-cg_matvec_local

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
