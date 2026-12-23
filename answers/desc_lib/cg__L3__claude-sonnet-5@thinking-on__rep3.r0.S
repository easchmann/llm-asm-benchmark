/* x86-64 GNU assembler (AT&T syntax) implementation of
 *   double cg(long nx, long ny, long nz, long iters,
 *             const double *b, double *x, double *work)
 *
 * work must hold 3*nx*ny*nz doubles, used as:
 *   work[0 .. n-1]       -> r
 *   work[n .. 2n-1]      -> p
 *   work[2n .. 3n-1]     -> Ap
 *
 * Register usage (persistent across the whole function body):
 *   %r12 = nx
 *   %r13 = ny
 *   %r14 = nz
 *   %r15 = stride_i_bytes = ny*nz*8
 *   %r9  = stride_j_bytes = nz*8
 *   %rbx = n = nx*ny*nz
 *   %rbp = b pointer
 *   %r11 = iters remaining
 *
 * Stack slots (relative to %rsp, after frame setup):
 *   0(%rsp)  = x pointer
 *   8(%rsp)  = r pointer  (work)
 *   16(%rsp) = p pointer  (work + n)
 *   24(%rsp) = Ap pointer (work + 2n)
 */

    .section .rodata
    .align 8
six_const:
    .double 6.0

    .section .text

/* ---- macros ---------------------------------------------------- */

/* APPLY_A SOFF, DOFF : dst[idx] = A * src[idx] for all grid points
 * src pointer stored at SOFF(%rsp), dst pointer stored at DOFF(%rsp)
 */
    .macro APPLY_A SOFF, DOFF
    mov \SOFF(%rsp), %rax
    mov \DOFF(%rsp), %rcx
    xorq %rdx, %rdx
.Lai\@:
    xorq %rsi, %rsi
.Laj\@:
    xorq %rdi, %rdi
.Lak\@:
    movsd (%rax), %xmm0
    mulsd %xmm13, %xmm0

    testq %rdx, %rdx
    jz .Lilo\@
    movq %rax, %r8
    subq %r15, %r8
    movsd (%r8), %xmm1
    subsd %xmm1, %xmm0
.Lilo\@:
    leaq 1(%rdx), %r8
    cmpq %r12, %r8
    jge .Lihi\@
    movq %rax, %r8
    addq %r15, %r8
    movsd (%r8), %xmm1
    subsd %xmm1, %xmm0
.Lihi\@:

    testq %rsi, %rsi
    jz .Ljlo\@
    movq %rax, %r8
    subq %r9, %r8
    movsd (%r8), %xmm1
    subsd %xmm1, %xmm0
.Ljlo\@:
    leaq 1(%rsi), %r8
    cmpq %r13, %r8
    jge .Ljhi\@
    movq %rax, %r8
    addq %r9, %r8
    movsd (%r8), %xmm1
    subsd %xmm1, %xmm0
.Ljhi\@:

    testq %rdi, %rdi
    jz .Lklo\@
    movsd -8(%rax), %xmm1
    subsd %xmm1, %xmm0
.Lklo\@:
    leaq 1(%rdi), %r8
    cmpq %r14, %r8
    jge .Lkhi\@
    movsd 8(%rax), %xmm1
    subsd %xmm1, %xmm0
.Lkhi\@:

    movsd %xmm0, (%rcx)

    addq $8, %rax
    addq $8, %rcx
    incq %rdi
    cmpq %r14, %rdi
    jl .Lak\@

    incq %rsi
    cmpq %r13, %rsi
    jl .Laj\@

    incq %rdx
    cmpq %r12, %rdx
    jl .Lai\@
    .endm

/* DOT AOFF, BOFF : result (A . B) left in %xmm0 */
    .macro DOT AOFF, BOFF
    mov \AOFF(%rsp), %rax
    mov \BOFF(%rsp), %rcx
    mov %rbx, %rdx
    xorpd %xmm0, %xmm0
.Ld\@:
    testq %rdx, %rdx
    jz .Lddone\@
    movsd (%rax), %xmm1
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq $8, %rcx
    decq %rdx
    jmp .Ld\@
.Lddone\@:
    .endm

/* AXPY_ADD DOFF, SOFF, ALPHA : dst[i] += ALPHA*src[i] */
    .macro AXPY_ADD DOFF, SOFF, ALPHA
    mov \DOFF(%rsp), %rax
    mov \SOFF(%rsp), %rcx
    mov %rbx, %rdx
.Laa\@:
    testq %rdx, %rdx
    jz .Laadone\@
    movsd (%rcx), %xmm10
    mulsd \ALPHA, %xmm10
    movsd (%rax), %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm11, (%rax)
    addq $8, %rax
    addq $8, %rcx
    decq %rdx
    jmp .Laa\@
.Laadone\@:
    .endm

/* AXPY_SUB DOFF, SOFF, ALPHA : dst[i] -= ALPHA*src[i] */
    .macro AXPY_SUB DOFF, SOFF, ALPHA
    mov \DOFF(%rsp), %rax
    mov \SOFF(%rsp), %rcx
    mov %rbx, %rdx
.Las\@:
    testq %rdx, %rdx
    jz .Lasdone\@
    movsd (%rcx), %xmm10
    mulsd \ALPHA, %xmm10
    movsd (%rax), %xmm11
    subsd %xmm10, %xmm11
    movsd %xmm11, (%rax)
    addq $8, %rax
    addq $8, %rcx
    decq %rdx
    jmp .Las\@
.Lasdone\@:
    .endm

/* PUPD ROFF, POFF, BETA : p[i] = r[i] + BETA*p[i] */
    .macro PUPD ROFF, POFF, BETA
    mov \POFF(%rsp), %rax
    mov \ROFF(%rsp), %rcx
    mov %rbx, %rdx
.Lpu\@:
    testq %rdx, %rdx
    jz .Lpudone\@
    movsd (%rax), %xmm10
    mulsd \BETA, %xmm10
    movsd (%rcx), %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm11, (%rax)
    addq $8, %rax
    addq $8, %rcx
    decq %rdx
    jmp .Lpu\@
.Lpudone\@:
    .endm

/* ---- function ---------------------------------------------------- */

    .globl cg
    .type cg,@function
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp

    /* args: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x, work at 88(%rsp) */
    mov %rdi, %r12          /* nx */
    mov %rsi, %r13          /* ny */
    mov %rdx, %r14          /* nz */
    mov %rcx, %r11          /* iters */
    mov %r8,  %rbp          /* b   */
    mov %r9,  (%rsp)        /* x_ptr */

    mov 88(%rsp), %r10      /* work pointer (7th arg, on stack) */

    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %rbx          /* n = nx*ny*nz */

    mov %r13, %rax
    imul %r14, %rax
    shl $3, %rax
    mov %rax, %r15          /* stride_i_bytes = ny*nz*8 */

    mov %r14, %rax
    shl $3, %rax
    mov %rax, %r9           /* stride_j_bytes = nz*8 */

    mov %r10, 8(%rsp)       /* r_ptr = work */
    lea (%r10,%rbx,8), %rax
    mov %rax, 16(%rsp)      /* p_ptr = work + n */
    lea (%rax,%rbx,8), %rax
    mov %rax, 24(%rsp)      /* Ap_ptr = work + 2n */

    movsd six_const(%rip), %xmm13

    /* Ap_ptr <- A * x */
    APPLY_A 0, 24

    /* r = b - A*x ; p = r */
    mov %rbp, %rax
    mov 24(%rsp), %rcx
    mov 8(%rsp), %rsi
    mov 16(%rsp), %rdi
    mov %rbx, %rdx
.Linit_loop:
    testq %rdx, %rdx
    jz .Linit_done
    movsd (%rax), %xmm0
    movsd (%rcx), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    movsd %xmm0, (%rdi)
    addq $8, %rax
    addq $8, %rcx
    addq $8, %rsi
    addq $8, %rdi
    decq %rdx
    jmp .Linit_loop
.Linit_done:

    DOT 8, 8
    movapd %xmm0, %xmm15     /* rr */

.Lmain_loop:
    testq %r11, %r11
    jz .Lmain_done

    /* Ap = A * p */
    APPLY_A 16, 24

    /* pAp = p . Ap */
    DOT 16, 24
    movapd %xmm0, %xmm2

    /* alpha = rr / pAp */
    movapd %xmm15, %xmm3
    divsd %xmm2, %xmm3

    /* x += alpha*p ; r -= alpha*Ap */
    AXPY_ADD 0, 16, %xmm3
    AXPY_SUB 8, 24, %xmm3

    /* rr_new = r . r */
    DOT 8, 8
    movapd %xmm0, %xmm14

    /* beta = rr_new / rr_old */
    movapd %xmm14, %xmm4
    divsd %xmm15, %xmm4

    /* p = r + beta*p */
    PUPD 8, 16, %xmm4

    movapd %xmm14, %xmm15    /* rr = rr_new */

    decq %r11
    jmp .Lmain_loop

.Lmain_done:
    movapd %xmm15, %xmm0

    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg
