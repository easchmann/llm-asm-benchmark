/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 argument registers on entry:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 *   r8  = b,  r9  = x,  work = [rbp+16] (7th arg, on stack)
 *
 * work layout: three arrays of n = nx*ny*nz doubles:
 *   r  = work + 0*n
 *   p  = work + 1*n
 *   Ap = work + 2*n
 */

    .text
    .globl cg
    .type cg,@function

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
    .equ OFF_RR,    -88    /* r^T r (current) as double */
    .equ FRAMESZ,   96

cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx
    sub     $FRAMESZ, %rsp

    /* Load work pointer from stack (7th arg) */
    mov     16(%rbp), %rax      /* work */

    mov     %rdi, OFF_NX(%rbp)
    mov     %rsi, OFF_NY(%rbp)
    mov     %rdx, OFF_NZ(%rbp)
    mov     %rcx, OFF_ITERS(%rbp)
    mov     %r8,  OFF_B(%rbp)
    mov     %r9,  OFF_X(%rbp)

    /* n = nx*ny*nz */
    mov     %rdi, %rcx
    imul    %rsi, %rcx
    imul    %rdx, %rcx
    mov     %rcx, OFF_N(%rbp)

    /* r = work, p = work + n, ap = work + 2n */
    mov     %rax, OFF_R(%rbp)
    lea     (%rax, %rcx, 8), %rdx
    mov     %rdx, OFF_P(%rbp)
    lea     (%rdx, %rcx, 8), %rdx
    mov     %rdx, OFF_AP(%rbp)

    /* ---- compute Ap0 = A * x  (store into ap buffer) ---- */
    mov     OFF_X(%rbp), %rdi      /* in = x */
    mov     OFF_AP(%rbp), %rsi     /* out = ap */
    call    cg_matvec_local

    /* r = b - Ap ; p = r */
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

    mov     OFF_ITERS(%rbp), %rcx
    test    %rcx, %rcx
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
    movsd   OFF_RR(%rbp), %xmm1    /* rr */
    movsd   %xmm1, %xmm2           /* rr_old */
    divsd   %xmm0, %xmm1           /* alpha = rr/pAp */

    /* x += alpha*p ; r -= alpha*Ap */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_X(%rbp), %rdi
    mov     OFF_P(%rbp), %rsi
    mov     OFF_R(%rbp), %rdx
    mov     OFF_AP(%rbp), %r8
    xor     %rax, %rax
7:
    cmp     %rcx, %rax
    jge     8f
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rdi,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi,%rax,8)

    movsd   (%r8,%rax,8), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   (%rdx,%rax,8), %xmm6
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
    movsd   %xmm0, %xmm7
    movsd   %xmm0, OFF_RR(%rbp)
    divsd   %xmm2, %xmm7           /* beta = new_rr/old_rr */

    /* p = r + beta*p */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_P(%rbp), %rsi
    mov     OFF_R(%rbp), %rdx
    xor     %rax, %rax
11:
    cmp     %rcx, %rax
    jge     12f
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   %xmm7, %xmm3
    movsd   (%rdx,%rax,8), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rsi,%rax,8)
    inc     %rax
    jmp     11b
12:
    mov     OFF_ITERS(%rbp), %rcx
    dec     %rcx
    mov     %rcx, OFF_ITERS(%rbp)
    test    %rcx, %rcx
    jnz     iter_loop

done_loop:
    movsd   OFF_RR(%rbp), %xmm0

    add     $FRAMESZ, %rsp
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size cg, .-cg

/*
 * Local helper: out[idx] = 6*in[idx] - sum of in[neighbors]
 * (0 outside grid), for idx in [0, n). in = rdi, out = rsi on entry.
 * Reads nx, ny, nz from the caller's frame via rbp.
 *
 * This helper is called only from within cg, after cg has already
 * saved r12-r15 and rbx on the stack. It must not clobber rbp, rsp,
 * or any of the registers that are callee-saved per the SysV ABI
 * (rbx, r12, r13, r14, r15) without restoring them, since the ABI
 * contract for `cg` requires those to be preserved across the call
 * to `cg` as a whole; using local saves inside cg already covers
 * that, but to keep this helper self-contained and robust we avoid
 * using those registers here entirely except where unavoidable, and
 * in that case we save/restore them.
 *
 * Register assignment for the whole helper:
 *   r8  = in pointer
 *   r9  = out pointer
 *   r10 = nx
 *   r11 = ny
 *   rcx = nz
 *   rax = idx
 *   rdx = i
 *   rdi = j
 *   rsi = k
 *   rbx = ny*nz (precomputed, constant per call) -- saved/restored
 *   r12, r13 = scratch for neighbor index math -- saved/restored
 */
cg_matvec_local:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r8
    mov     %rsi, %r9
    mov     OFF_NX(%rbp), %r10
    mov     OFF_NY(%rbp), %r11
    mov     OFF_NZ(%rbp), %rcx
    mov     %r11, %rbx
    imul    %rcx, %rbx          /* rbx = ny*nz */

    xor     %rax, %rax
    xor     %rdx, %rdx
mv_i_loop:
    cmp     %r10, %rdx
    jge     mv_done
    xor     %rdi, %rdi
mv_j_loop:
    cmp     %r11, %rdi
    jge     mv_i_next
    xor     %rsi, %rsi
mv_k_loop:
    cmp     %rcx, %rsi
    jge     mv_j_next

    movsd   (%r8,%rax,8), %xmm0
    movsd   .Lsix(%rip), %xmm1
    mulsd   %xmm0, %xmm1

    /* i-1: idx - ny*nz */
    test    %rdx, %rdx
    jz      mv_skip_im1
    mov     %rax, %r12
    sub     %rbx, %r12
    movsd   (%r8,%r12,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_im1:
    /* i+1: idx + ny*nz */
    mov     %rdx, %r12
    inc     %r12
    cmp     %r10, %r12
    jge     mv_skip_ip1
    mov     %rax, %r13
    add     %rbx, %r13
    movsd   (%r8,%r13,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_ip1:
    /* j-1: idx - nz */
    test    %rdi, %rdi
    jz      mv_skip_jm1
    mov     %rax, %r12
    sub     %rcx, %r12
    movsd   (%r8,%r12,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_jm1:
    /* j+1: idx + nz */
    mov     %rdi, %r12
    inc     %r12
    cmp     %r11, %r12
    jge     mv_skip_jp1
    mov     %rax, %r13
    add     %rcx, %r13
    movsd   (%r8,%r13,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_jp1:
    /* k-1: idx - 1 */
    test    %rsi, %rsi
    jz      mv_skip_km1
    mov     %rax, %r12
    dec     %r12
    movsd   (%r8,%r12,8), %xmm2
    subsd   %xmm2, %xmm1
mv_skip_km1:
    /* k+1: idx + 1 */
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
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size cg_matvec_local, .-cg_matvec_local

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
