/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64 argument registers on entry:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 *   r8  = b,  r9  = x,  work passed on stack at [rbp+16] (7th arg)
 *
 * work layout: three arrays of n = nx*ny*nz doubles:
 *   r  = work + 0*n
 *   p  = work + 1*n
 *   Ap = work + 2*n
 *
 * Stack frame layout (rbp-based):
 *   rbp+0           saved rbp
 *   rbp-8            saved rbx
 *   rbp-16           saved r12
 *   rbp-24           saved r13
 *   rbp-32           saved r14
 *   rbp-40           saved r15
 *   rbp-48 .. down   local variables (OFF_* below), well clear of
 *                    the saved-register area above.
 */

    .text
    .globl cg
    .type cg,@function

    .equ OFF_NX,    -56
    .equ OFF_NY,    -64
    .equ OFF_NZ,    -72
    .equ OFF_N,     -80
    .equ OFF_B,     -88
    .equ OFF_X,     -96
    .equ OFF_R,     -104
    .equ OFF_P,     -112
    .equ OFF_AP,    -120
    .equ OFF_ITERS, -128
    .equ OFF_RR,    -136
    .equ OFF_NYNZ,  -144
    .equ OFF_IN,    -152
    .equ OFF_OUT,   -160
    .equ FRAMESZ,   160

cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FRAMESZ, %rsp

    mov     16(%rbp), %r10          /* 7th arg: work */

    mov     %rdi, OFF_NX(%rbp)
    mov     %rsi, OFF_NY(%rbp)
    mov     %rdx, OFF_NZ(%rbp)
    mov     %rcx, OFF_ITERS(%rbp)
    mov     %r8,  OFF_B(%rbp)
    mov     %r9,  OFF_X(%rbp)

    /* n = nx*ny*nz */
    mov     %rdi, %rax
    imul    %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, OFF_N(%rbp)

    /* ny*nz */
    mov     %rsi, %rcx
    imul    %rdx, %rcx
    mov     %rcx, OFF_NYNZ(%rbp)

    /* r = work, p = work+n, ap = work+2n */
    mov     %r10, OFF_R(%rbp)
    lea     (%r10, %rax, 8), %rcx
    mov     %rcx, OFF_P(%rbp)
    lea     (%rcx, %rax, 8), %rcx
    mov     %rcx, OFF_AP(%rbp)

    /* ---- Ap0 = A * x ---- */
    mov     OFF_X(%rbp), %rdi
    mov     OFF_AP(%rbp), %rsi
    call    cg_matvec

    /* r = b - Ap ; p = r */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_B(%rbp), %rsi
    mov     OFF_AP(%rbp), %rdx
    mov     OFF_R(%rbp), %rdi
    mov     OFF_P(%rbp), %r8
    xor     %rax, %rax
L1_init:
    cmp     %rcx, %rax
    jge     L1_init_done
    movsd   (%rsi,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     L1_init
L1_init_done:

    /* rr = r^T r */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_R(%rbp), %rsi
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
L2_rr0:
    cmp     %rcx, %rax
    jge     L2_rr0_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     L2_rr0
L2_rr0_done:
    movsd   %xmm0, OFF_RR(%rbp)

    mov     OFF_ITERS(%rbp), %rcx
    test    %rcx, %rcx
    jle     L_done

L_iter:
    /* Ap = A * p */
    mov     OFF_P(%rbp), %rdi
    mov     OFF_AP(%rbp), %rsi
    call    cg_matvec

    /* pAp = p^T Ap */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_P(%rbp), %rsi
    mov     OFF_AP(%rbp), %rdx
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
L3_pap:
    cmp     %rcx, %rax
    jge     L3_pap_done
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     L3_pap
L3_pap_done:
    movsd   OFF_RR(%rbp), %xmm1
    movsd   %xmm1, %xmm2           /* rr_old, kept for beta denom */
    divsd   %xmm0, %xmm1           /* alpha = rr_old/pAp */

    /* x += alpha*p ; r -= alpha*Ap */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_X(%rbp), %rdi
    mov     OFF_P(%rbp), %rsi
    mov     OFF_R(%rbp), %rdx
    mov     OFF_AP(%rbp), %r8
    xor     %rax, %rax
L4_update:
    cmp     %rcx, %rax
    jge     L4_update_done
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
    jmp     L4_update
L4_update_done:

    /* new rr = r^T r */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_R(%rbp), %rsi
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
L5_rr1:
    cmp     %rcx, %rax
    jge     L5_rr1_done
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm0
    inc     %rax
    jmp     L5_rr1
L5_rr1_done:
    movsd   %xmm0, %xmm7
    movsd   %xmm0, OFF_RR(%rbp)
    divsd   %xmm2, %xmm7           /* beta = new_rr / rr_old */

    /* p = r + beta*p */
    mov     OFF_N(%rbp), %rcx
    mov     OFF_P(%rbp), %rsi
    mov     OFF_R(%rbp), %rdx
    xor     %rax, %rax
L6_pupd:
    cmp     %rcx, %rax
    jge     L6_pupd_done
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   %xmm7, %xmm3
    movsd   (%rdx,%rax,8), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rsi,%rax,8)
    inc     %rax
    jmp     L6_pupd
L6_pupd_done:

    mov     OFF_ITERS(%rbp), %rcx
    dec     %rcx
    mov     %rcx, OFF_ITERS(%rbp)
    test    %rcx, %rcx
    jnz     L_iter

L_done:
    movsd   OFF_RR(%rbp), %xmm0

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
 * cg_matvec: out[idx] = 6*in[idx] - sum of in[neighbors] (0 outside grid)
 * Entry: rdi = in pointer, rsi = out pointer.
 * Reads nx, ny, nz, ny*nz from cg's frame via rbp (only called from
 * cg, while cg's rbp is live). Uses r12/r13/r14 as scratch but saves
 * and restores them, since those slots in cg's frame hold cg's
 * caller's saved register values and must not be disturbed.
 */
cg_matvec:
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, OFF_IN(%rbp)
    mov     %rsi, OFF_OUT(%rbp)

    mov     OFF_NX(%rbp), %r8     /* nx */
    mov     OFF_NY(%rbp), %r9     /* ny */
    mov     OFF_NZ(%rbp), %r10    /* nz */
    mov     OFF_NYNZ(%rbp), %r11  /* ny*nz */

    xor     %rax, %rax            /* idx */
    xor     %rdx, %rdx            /* i */
mv_i_loop:
    cmp     %r8, %rdx
    jge     mv_done
    xor     %rdi, %rdi            /* j */
mv_j_loop:
    cmp     %r9, %rdi
    jge     mv_i_next
    xor     %rsi, %rsi            /* k */
mv_k_loop:
    cmp     %r10, %rsi
    jge     mv_j_next

    mov     OFF_IN(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm0
    mulsd   .Lsix(%rip), %xmm0

    /* i-1 */
    test    %rdx, %rdx
    jz      mv_skip_im1
    mov     %rax, %r12
    sub     %r11, %r12
    movsd   (%rcx,%r12,8), %xmm1
    subsd   %xmm1, %xmm0
mv_skip_im1:
    /* i+1 */
    lea     1(%rdx), %r12
    cmp     %r8, %r12
    jge     mv_skip_ip1
    mov     %rax, %r13
    add     %r11, %r13
    movsd   (%rcx,%r13,8), %xmm1
    subsd   %xmm1, %xmm0
mv_skip_ip1:
    /* j-1 */
    test    %rdi, %rdi
    jz      mv_skip_jm1
    mov     %rax, %r12
    sub     %r10, %r12
    movsd   (%rcx,%r12,8), %xmm1
    subsd   %xmm1, %xmm0
mv_skip_jm1:
    /* j+1 */
    lea     1(%rdi), %r12
    cmp     %r9, %r12
    jge     mv_skip_jp1
    mov     %rax, %r13
    add     %r10, %r13
    movsd   (%rcx,%r13,8), %xmm1
    subsd   %xmm1, %xmm0
mv_skip_jp1:
    /* k-1 */
    test    %rsi, %rsi
    jz      mv_skip_km1
    lea     -1(%rax), %r12
    movsd   (%rcx,%r12,8), %xmm1
    subsd   %xmm1, %xmm0
mv_skip_km1:
    /* k+1 */
    lea     1(%rsi), %r12
    cmp     %r10, %r12
    jge     mv_skip_kp1
    lea     1(%rax), %r13
    movsd   (%rcx,%r13,8), %xmm1
    subsd   %xmm1, %xmm0
mv_skip_kp1:

    mov     OFF_OUT(%rbp), %r14
    movsd   %xmm0, (%r14,%rax,8)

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
    pop     %r14
    pop     %r13
    pop     %r12
    ret
    .size cg_matvec, .-cg_matvec

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
