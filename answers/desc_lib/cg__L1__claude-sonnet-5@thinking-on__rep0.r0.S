/* x86-64 AT&T-syntax implementation of:
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * work must hold 3*nx*ny*nz doubles, used as r,p,q arrays.
 *
 * Register usage (persistent across the whole function):
 *   r12 = nx
 *   r13 = ny
 *   r14 = nz
 *   r15 = iters (counts down)
 *   rbx = b
 *   rbp = x
 *   r11 = r_ptr  (work + 0)
 *   r8  = p_ptr  (work + n)
 *   r9  = q_ptr  (work + 2n)
 *   xmm14 = constant 6.0
 *   xmm15 = rr
 *
 * Stack locals (fixed, 64 bytes), offsets from rsp (rsp doesn't move
 * after the initial allocation):
 *   0(%rsp)  = nz8    (nz*8)
 *   8(%rsp)  = nynz8  (ny*nz*8)
 *   16(%rsp) = nxm1   (nx-1)
 *   24(%rsp) = nym1   (ny-1)
 *   32(%rsp) = nzm1   (nz-1)
 *   40(%rsp) = n      (nx*ny*nz)
 *
 * No calls to any other function are made anywhere in this file;
 * all reuse is done via assembler .macro expansion (compile-time
 * text substitution), not via call/ret.
 */

    .section .rodata
    .align 8
six:
    .double 6.0

    .text

/* ---- stencil: dst = A(src) ------------------------------------- */
.macro STENCIL src, dst
    xor %eax, %eax
.Lsi_loop\@:
    cmp %r12, %rax
    jge .Lsi_done\@
    xor %ecx, %ecx
.Lsj_loop\@:
    cmp %r13, %rcx
    jge .Lsj_done\@
    mov %rax, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    imul %r14, %rdx
    lea (\src,%rdx,8), %rsi
    lea (\dst,%rdx,8), %rdi
    xor %edx, %edx
.Lsk_loop\@:
    cmp %r14, %rdx
    jge .Lsk_done\@
    movsd (%rsi), %xmm0
    mulsd %xmm14, %xmm0

    test %rdx, %rdx
    jz .Lskm_skip\@
    movsd -8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.Lskm_skip\@:
    mov 32(%rsp), %r10
    cmp %r10, %rdx
    jge .Lskp_skip\@
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.Lskp_skip\@:

    test %rcx, %rcx
    jz .Lsjm_skip\@
    mov 0(%rsp), %r10
    neg %r10
    movsd (%rsi,%r10), %xmm1
    subsd %xmm1, %xmm0
.Lsjm_skip\@:
    mov 24(%rsp), %r10
    cmp %r10, %rcx
    jge .Lsjp_skip\@
    mov 0(%rsp), %r10
    movsd (%rsi,%r10), %xmm1
    subsd %xmm1, %xmm0
.Lsjp_skip\@:

    test %rax, %rax
    jz .Lsim_skip\@
    mov 8(%rsp), %r10
    neg %r10
    movsd (%rsi,%r10), %xmm1
    subsd %xmm1, %xmm0
.Lsim_skip\@:
    mov 16(%rsp), %r10
    cmp %r10, %rax
    jge .Lsip_skip\@
    mov 8(%rsp), %r10
    movsd (%rsi,%r10), %xmm1
    subsd %xmm1, %xmm0
.Lsip_skip\@:

    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    inc %rdx
    jmp .Lsk_loop\@
.Lsk_done\@:
    inc %rcx
    jmp .Lsj_loop\@
.Lsj_done\@:
    inc %rax
    jmp .Lsi_loop\@
.Lsi_done\@:
.endm

/* ---- dot product: xmm0 = sum a[i]*b[i] -------------------------- */
.macro DOTPROD aptr, bptr
    mov 40(%rsp), %rcx
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
    test %rcx, %rcx
    jz .Ldot_end\@
.Ldot_loop\@:
    movsd (\aptr,%rsi), %xmm1
    movsd (\bptr,%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    dec %rcx
    jnz .Ldot_loop\@
.Ldot_end\@:
.endm

/* ---- dst[i] = bptr[i] - aptr[i] (dst may alias aptr) ------------ */
.macro VSUB_REV dst, bptr, aptr
    mov 40(%rsp), %rcx
    xor %rsi, %rsi
    test %rcx, %rcx
    jz .Lvs_end\@
.Lvs_loop\@:
    movsd (\bptr,%rsi), %xmm0
    movsd (\aptr,%rsi), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (\dst,%rsi)
    add $8, %rsi
    dec %rcx
    jnz .Lvs_loop\@
.Lvs_end\@:
.endm

/* ---- dst[i] = src[i] -------------------------------------------- */
.macro VCOPY dst, src
    mov 40(%rsp), %rcx
    xor %rsi, %rsi
    test %rcx, %rcx
    jz .Lvc_end\@
.Lvc_loop\@:
    movsd (\src,%rsi), %xmm0
    movsd %xmm0, (\dst,%rsi)
    add $8, %rsi
    dec %rcx
    jnz .Lvc_loop\@
.Lvc_end\@:
.endm

/* ---- dst[i] += scalar*src[i] ------------------------------------ */
.macro AXPY dst, src, scalar
    mov 40(%rsp), %rcx
    xor %rsi, %rsi
    test %rcx, %rcx
    jz .Lax_end\@
.Lax_loop\@:
    movsd (\src,%rsi), %xmm0
    mulsd \scalar, %xmm0
    movsd (\dst,%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (\dst,%rsi)
    add $8, %rsi
    dec %rcx
    jnz .Lax_loop\@
.Lax_end\@:
.endm

/* ---- dst[i] -= scalar*src[i] ------------------------------------ */
.macro AXMY dst, src, scalar
    mov 40(%rsp), %rcx
    xor %rsi, %rsi
    test %rcx, %rcx
    jz .Lamy_end\@
.Lamy_loop\@:
    movsd (\src,%rsi), %xmm0
    mulsd \scalar, %xmm0
    movsd (\dst,%rsi), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (\dst,%rsi)
    add $8, %rsi
    dec %rcx
    jnz .Lamy_loop\@
.Lamy_end\@:
.endm

/* ---- pptr[i] = rptr[i] + scalar*pptr[i] ------------------------- */
.macro UPDATE_P pptr, rptr, scalar
    mov 40(%rsp), %rcx
    xor %rsi, %rsi
    test %rcx, %rcx
    jz .Lup_end\@
.Lup_loop\@:
    movsd (\pptr,%rsi), %xmm0
    mulsd \scalar, %xmm0
    movsd (\rptr,%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (\pptr,%rsi)
    add $8, %rsi
    dec %rcx
    jnz .Lup_loop\@
.Lup_end\@:
.endm

    .globl cg
    .type cg, @function
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    mov 120(%rsp), %r10      /* work pointer (7th arg, on stack) */

    mov %rdi, %r12           /* nx */
    mov %rsi, %r13           /* ny */
    mov %rdx, %r14           /* nz */
    mov %rcx, %r15           /* iters */
    mov %r8, %rbx            /* b */
    mov %r9, %rbp            /* x */

    movsd six(%rip), %xmm14

    /* n = nx*ny*nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, 40(%rsp)

    /* nbytes = n*8 */
    mov %rax, %rcx
    shl $3, %rcx

    mov %r10, %r11            /* r_ptr = work */
    lea (%r10,%rcx), %r8      /* p_ptr = work + n */
    lea (%r8,%rcx), %r9       /* q_ptr = p_ptr + n */

    mov %r14, %rax
    shl $3, %rax
    mov %rax, 0(%rsp)         /* nz8 */

    mov %r13, %rax
    imul %r14, %rax
    shl $3, %rax
    mov %rax, 8(%rsp)         /* nynz8 */

    lea -1(%r12), %rax
    mov %rax, 16(%rsp)        /* nxm1 */

    lea -1(%r13), %rax
    mov %rax, 24(%rsp)        /* nym1 */

    lea -1(%r14), %rax
    mov %rax, 32(%rsp)        /* nzm1 */

    /* r_ptr = A(x) */
    STENCIL %rbp, %r11
    /* r_ptr = b - r_ptr  => r = b - A(x) */
    VSUB_REV %r11, %rbx, %r11
    /* p_ptr = r_ptr */
    VCOPY %r8, %r11
    /* rr = r.r */
    DOTPROD %r11, %r11
    movsd %xmm0, %xmm15

    test %r15, %r15
    jz .Lcg_done
.Lcg_loop:
    /* q = A(p) */
    STENCIL %r8, %r9
    /* pq = p.q */
    DOTPROD %r8, %r9
    /* alpha = rr / pq */
    movsd %xmm15, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm12

    /* x += alpha*p */
    AXPY %rbp, %r8, %xmm12
    /* r -= alpha*q */
    AXMY %r11, %r9, %xmm12

    /* rr_new = r.r */
    DOTPROD %r11, %r11
    movsd %xmm0, %xmm13
    /* beta = rr_new / rr */
    movsd %xmm0, %xmm1
    divsd %xmm15, %xmm1
    movsd %xmm1, %xmm11

    /* p = r + beta*p */
    UPDATE_P %r8, %r11, %xmm11

    movsd %xmm13, %xmm15

    dec %r15
    jnz .Lcg_loop
.Lcg_done:
    movsd %xmm15, %xmm0

    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg
