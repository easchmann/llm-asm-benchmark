/* x86-64 GNU assembler (AT&T syntax) implementation of:
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient solver for the 7-point Laplacian stencil on a
 * nx x ny x nz grid.  work must have room for 3*nx*ny*nz doubles,
 * used as r, p, q arrays (each nx*ny*nz doubles).
 *
 * Register usage (persistent across the whole function body):
 *   r8  = bpointer (arg5)
 *   r9  = x pointer (arg6)
 *   r10 = p pointer (= work + n)
 *   r11 = q pointer (= work + 2n)
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 *   r15 = n = nx*ny*nz
 *   rbx = iters (decremented to 0)
 *   rbp = r pointer (= work)
 *   xmm13 = rr (current residual norm squared)
 *   xmm14 = beta (scratch, valid during update-C phase)
 *   xmm15 = alpha (scratch, valid during update-B phase)
 */

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .text
    .globl cg
    .type cg,@function
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov 56(%rsp), %rbp      /* rbp = work (7th arg, from stack) */

    mov %rdi, %r12          /* nx */
    mov %rsi, %r13          /* ny */
    mov %rdx, %r14          /* nz */
    mov %rcx, %rbx          /* iters */
    /* r8 = b, r9 = x already in place */

    mov %r12, %r15
    imul %r13, %r15
    imul %r14, %r15         /* r15 = n = nx*ny*nz */

    lea (%rbp,%r15,8), %r10 /* r10 = p = work + n */
    lea (%r10,%r15,8), %r11 /* r11 = q = work + 2n */

    /* ================= q = A(x)  (U = r9, OUT = r11) ================= */
    mov %r13, %rdi
    imul %r14, %rdi          /* rdi = slab = ny*nz */
    xor %rsi, %rsi           /* idx = 0 */
    xor %rax, %rax           /* i = 0 */
.Ls1_iloop:
    cmp %r12, %rax
    jge .Ls1_idone
    xor %rcx, %rcx           /* j = 0 */
.Ls1_jloop:
    cmp %r13, %rcx
    jge .Ls1_jdone
    xor %rdx, %rdx           /* k = 0 */
.Ls1_kloop:
    cmp %r14, %rdx
    jge .Ls1_kdone

    movsd (%r9,%rsi,8), %xmm0
    movsd .LC6(%rip), %xmm1
    mulsd %xmm1, %xmm0       /* xmm0 = 6*u */

    test %rax, %rax
    jz .Ls1_skip_im1
    sub %rdi, %rsi
    movsd (%r9,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    add %rdi, %rsi
.Ls1_skip_im1:

    inc %rax
    cmp %r12, %rax
    jl .Ls1_do_ip1
    dec %rax
    jmp .Ls1_skip_ip1
.Ls1_do_ip1:
    dec %rax
    add %rdi, %rsi
    movsd (%r9,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    sub %rdi, %rsi
.Ls1_skip_ip1:

    test %rcx, %rcx
    jz .Ls1_skip_jm1
    sub %r14, %rsi
    movsd (%r9,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    add %r14, %rsi
.Ls1_skip_jm1:

    inc %rcx
    cmp %r13, %rcx
    jl .Ls1_do_jp1
    dec %rcx
    jmp .Ls1_skip_jp1
.Ls1_do_jp1:
    dec %rcx
    add %r14, %rsi
    movsd (%r9,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    sub %r14, %rsi
.Ls1_skip_jp1:

    test %rdx, %rdx
    jz .Ls1_skip_km1
    dec %rsi
    movsd (%r9,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    inc %rsi
.Ls1_skip_km1:

    inc %rdx
    cmp %r14, %rdx
    jl .Ls1_do_kp1
    dec %rdx
    jmp .Ls1_skip_kp1
.Ls1_do_kp1:
    dec %rdx
    inc %rsi
    movsd (%r9,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    dec %rsi
.Ls1_skip_kp1:

    movsd %xmm0, (%r11,%rsi,8)
    inc %rsi

    inc %rdx
    jmp .Ls1_kloop
.Ls1_kdone:
    inc %rcx
    jmp .Ls1_jloop
.Ls1_jdone:
    inc %rax
    jmp .Ls1_iloop
.Ls1_idone:

    /* ================= r = b - q ; p = r ================= */
    xor %rax, %rax
.Linit_upd:
    cmp %r15, %rax
    jge .Linit_upd_done
    movsd (%r8,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    movsd %xmm0, (%r10,%rax,8)
    inc %rax
    jmp .Linit_upd
.Linit_upd_done:

    /* ================= rr = r.r ================= */
    xorps %xmm13, %xmm13
    xor %rax, %rax
.Linit_dot:
    cmp %r15, %rax
    jge .Linit_dot_done
    movsd (%rbp,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm13
    inc %rax
    jmp .Linit_dot
.Linit_dot_done:

    /* ================= main iteration loop ================= */
.Literloop:
    test %rbx, %rbx
    jz .Literloop_done

    /* ---- q = A(p)  (U = r10, OUT = r11) ---- */
    mov %r13, %rdi
    imul %r14, %rdi
    xor %rsi, %rsi
    xor %rax, %rax
.Ls2_iloop:
    cmp %r12, %rax
    jge .Ls2_idone
    xor %rcx, %rcx
.Ls2_jloop:
    cmp %r13, %rcx
    jge .Ls2_jdone
    xor %rdx, %rdx
.Ls2_kloop:
    cmp %r14, %rdx
    jge .Ls2_kdone

    movsd (%r10,%rsi,8), %xmm0
    movsd .LC6(%rip), %xmm1
    mulsd %xmm1, %xmm0

    test %rax, %rax
    jz .Ls2_skip_im1
    sub %rdi, %rsi
    movsd (%r10,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    add %rdi, %rsi
.Ls2_skip_im1:

    inc %rax
    cmp %r12, %rax
    jl .Ls2_do_ip1
    dec %rax
    jmp .Ls2_skip_ip1
.Ls2_do_ip1:
    dec %rax
    add %rdi, %rsi
    movsd (%r10,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    sub %rdi, %rsi
.Ls2_skip_ip1:

    test %rcx, %rcx
    jz .Ls2_skip_jm1
    sub %r14, %rsi
    movsd (%r10,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    add %r14, %rsi
.Ls2_skip_jm1:

    inc %rcx
    cmp %r13, %rcx
    jl .Ls2_do_jp1
    dec %rcx
    jmp .Ls2_skip_jp1
.Ls2_do_jp1:
    dec %rcx
    add %r14, %rsi
    movsd (%r10,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    sub %r14, %rsi
.Ls2_skip_jp1:

    test %rdx, %rdx
    jz .Ls2_skip_km1
    dec %rsi
    movsd (%r10,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    inc %rsi
.Ls2_skip_km1:

    inc %rdx
    cmp %r14, %rdx
    jl .Ls2_do_kp1
    dec %rdx
    jmp .Ls2_skip_kp1
.Ls2_do_kp1:
    dec %rdx
    inc %rsi
    movsd (%r10,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    dec %rsi
.Ls2_skip_kp1:

    movsd %xmm0, (%r11,%rsi,8)
    inc %rsi

    inc %rdx
    jmp .Ls2_kloop
.Ls2_kdone:
    inc %rcx
    jmp .Ls2_jloop
.Ls2_jdone:
    inc %rax
    jmp .Ls2_iloop
.Ls2_idone:

    /* ---- pq = p.q ---- */
    xorps %xmm0, %xmm0
    xor %rax, %rax
.Lpq_dot:
    cmp %r15, %rax
    jge .Lpq_dot_done
    movsd (%r10,%rax,8), %xmm1
    movsd (%r11,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Lpq_dot
.Lpq_dot_done:

    /* alpha = rr / pq */
    movsd %xmm13, %xmm15
    divsd %xmm0, %xmm15

    /* ---- x += alpha*p ; r -= alpha*q ---- */
    xor %rax, %rax
.LupdB:
    cmp %r15, %rax
    jge .LupdB_done
    movsd (%r10,%rax,8), %xmm1
    mulsd %xmm15, %xmm1
    movsd (%r9,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r9,%rax,8)

    movsd (%r11,%rax,8), %xmm3
    mulsd %xmm15, %xmm3
    movsd (%rbp,%rax,8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%rbp,%rax,8)

    inc %rax
    jmp .LupdB
.LupdB_done:

    /* ---- rr_new = r.r ---- */
    xorps %xmm0, %xmm0
    xor %rax, %rax
.Lrr_dot:
    cmp %r15, %rax
    jge .Lrr_dot_done
    movsd (%rbp,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Lrr_dot
.Lrr_dot_done:

    /* beta = rr_new / rr ; rr = rr_new */
    movsd %xmm0, %xmm14
    divsd %xmm13, %xmm14
    movsd %xmm0, %xmm13

    /* ---- p = r + beta*p ---- */
    xor %rax, %rax
.LupdC:
    cmp %r15, %rax
    jge .LupdC_done
    movsd (%r10,%rax,8), %xmm1
    mulsd %xmm14, %xmm1
    movsd (%rbp,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r10,%rax,8)
    inc %rax
    jmp .LupdC
.LupdC_done:

    dec %rbx
    jmp .Literloop
.Literloop_done:

    movsd %xmm13, %xmm0

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg
