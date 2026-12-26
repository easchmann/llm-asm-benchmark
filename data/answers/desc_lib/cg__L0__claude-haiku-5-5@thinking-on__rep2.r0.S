/* cg.S - conjugate gradient for the 7-point 3D Laplacian-like operator */
        .text
        .globl  cg
        .type   cg, @function

/*
 * Stack frame (after 6 pushes and sub $112, %rsp):
 *   0 nx, 8 ny, 16 nz, 24 iters, 32 b, 40 x, 48 r, 56 p, 64 q,
 *   72 n, 80 rr, 88 iteration counter, 96 alpha/beta, 104 rr_new
 *
 * Register use inside APPLY:
 *   rbx=nx, rbp=ny, r12=nz, r13=ny*nz, r14=u, r15=v,
 *   r8=i, r9=j, r10=k, r11=c, rax=(i*ny+j)*nz, rdi=temp, xmm2=6.0
 */

/* Load nx, ny, nz, ny*nz into callee-saved registers. */
.macro SETDIMS
        mov     0(%rsp), %rbx
        mov     8(%rsp), %rbp
        mov     16(%rsp), %r12
        mov     %rbp, %r13
        imul    %r12, %r13
.endm

/* v = apply(u); U and V are memory operands holding the pointers. */
.macro APPLY U, V
        movabs  $0x4018000000000000, %rax      /* 6.0 */
        movq    %rax, %xmm2
        mov     \U, %r14
        mov     \V, %r15
        xor     %r8d, %r8d                     /* i = 0 */
.Li_\@:
        cmp     %rbx, %r8
        jge     .Lidone_\@
        xor     %r9d, %r9d                     /* j = 0 */
.Lj_\@:
        cmp     %rbp, %r9
        jge     .Ljdone_\@
        mov     %r8, %rax
        imul    %rbp, %rax
        add     %r9, %rax
        imul    %r12, %rax                     /* rax = (i*ny+j)*nz */
        xor     %r10d, %r10d                   /* k = 0 */
.Lk_\@:
        cmp     %r12, %r10
        jge     .Lkdone_\@
        lea     (%rax,%r10,1), %r11            /* c = base + k */
        movsd   (%r14,%r11,8), %xmm0
        mulsd   %xmm2, %xmm0                   /* s = 6*u[c] */

        /* i > 0 : s -= u[c - ny*nz] */
        test    %r8, %r8
        je      .La_\@
        mov     %r11, %rdi
        sub     %r13, %rdi
        movsd   (%r14,%rdi,8), %xmm1
        subsd   %xmm1, %xmm0
.La_\@:
        /* i < nx-1 : s -= u[c + ny*nz] */
        lea     -1(%rbx), %rdi
        cmp     %rdi, %r8
        jge     .Lb_\@
        mov     %r11, %rdi
        add     %r13, %rdi
        movsd   (%r14,%rdi,8), %xmm1
        subsd   %xmm1, %xmm0
.Lb_\@:
        /* j > 0 : s -= u[c - nz] */
        test    %r9, %r9
        je      .Lc_\@
        mov     %r11, %rdi
        sub     %r12, %rdi
        movsd   (%r14,%rdi,8), %xmm1
        subsd   %xmm1, %xmm0
.Lc_\@:
        /* j < ny-1 : s -= u[c + nz] */
        lea     -1(%rbp), %rdi
        cmp     %rdi, %r9
        jge     .Ld_\@
        mov     %r11, %rdi
        add     %r12, %rdi
        movsd   (%r14,%rdi,8), %xmm1
        subsd   %xmm1, %xmm0
.Ld_\@:
        /* k > 0 : s -= u[c - 1] */
        test    %r10, %r10
        je      .Le_\@
        mov     %r11, %rdi
        sub     $1, %rdi
        movsd   (%r14,%rdi,8), %xmm1
        subsd   %xmm1, %xmm0
.Le_\@:
        /* k < nz-1 : s -= u[c + 1] */
        lea     -1(%r12), %rdi
        cmp     %rdi, %r10
        jge     .Lf_\@
        mov     %r11, %rdi
        add     $1, %rdi
        movsd   (%r14,%rdi,8), %xmm1
        subsd   %xmm1, %xmm0
.Lf_\@:
        movsd   %xmm0, (%r15,%r11,8)           /* v[c] = s */
        inc     %r10
        jmp     .Lk_\@
.Lkdone_\@:
        inc     %r9
        jmp     .Lj_\@
.Ljdone_\@:
        inc     %r8
        jmp     .Li_\@
.Lidone_\@:
.endm

/* xmm0 = sum_i A[i]*B[i]; A and B are memory operands holding pointers. */
.macro DOT A, B
        mov     \A, %rsi
        mov     \B, %rdi
        mov     72(%rsp), %rcx
        xor     %eax, %eax
        pxor    %xmm0, %xmm0
.Ldot_\@:
        cmp     %rcx, %rax
        jge     .Ldotend_\@
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   (%rdi,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        jmp     .Ldot_\@
.Ldotend_\@:
.endm

cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $112, %rsp

        mov     %rdi, 0(%rsp)                  /* nx */
        mov     %rsi, 8(%rsp)                  /* ny */
        mov     %rdx, 16(%rsp)                 /* nz */
        mov     %rcx, 24(%rsp)                 /* iters */
        mov     %r8, 32(%rsp)                  /* b */
        mov     %r9, 40(%rsp)                  /* x */
        mov     168(%rsp), %rax                /* work (7th argument) */
        mov     %rax, 48(%rsp)                 /* r = work */

        /* n = nx*ny*nz */
        mov     0(%rsp), %rax
        imul    8(%rsp), %rax
        imul    16(%rsp), %rax
        mov     %rax, 72(%rsp)

        /* rcx = 8n bytes; p = work + n; q = work + 2n */
        mov     72(%rsp), %rcx
        shl     $3, %rcx
        mov     48(%rsp), %rax
        lea     (%rax,%rcx,1), %rdx
        mov     %rdx, 56(%rsp)                 /* p */
        lea     (%rdx,%rcx,1), %rdx
        mov     %rdx, 64(%rsp)                 /* q */

        movq    $0, 88(%rsp)                   /* iteration counter */

        /* q = A*x */
        SETDIMS
        APPLY   40(%rsp), 64(%rsp)

        /* r = b - q; p = r */
        mov     72(%rsp), %rcx
        mov     32(%rsp), %rsi                 /* b */
        mov     48(%rsp), %rdi                 /* r */
        mov     56(%rsp), %rdx                 /* p */
        mov     64(%rsp), %r8                  /* q */
        xor     %eax, %eax
.Linit:
        cmp     %rcx, %rax
        jge     .Linit_end
        movsd   (%rsi,%rax,8), %xmm0
        subsd   (%r8,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        movsd   %xmm0, (%rdx,%rax,8)
        inc     %rax
        jmp     .Linit
.Linit_end:

        /* rr = dot(r, r) */
        DOT     48(%rsp), 48(%rsp)
        movsd   %xmm0, 80(%rsp)

.Lmain:
        mov     88(%rsp), %rax
        cmp     24(%rsp), %rax
        jge     .Lfinish

        /* q = A*p */
        SETDIMS
        APPLY   56(%rsp), 64(%rsp)

        /* alpha = rr / dot(p, q) */
        DOT     56(%rsp), 64(%rsp)
        movsd   80(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 96(%rsp)

        /* x += alpha*p; r -= alpha*q */
        mov     72(%rsp), %rcx
        mov     40(%rsp), %rsi                 /* x */
        mov     48(%rsp), %rdi                 /* r */
        mov     56(%rsp), %rdx                 /* p */
        mov     64(%rsp), %r8                  /* q */
        movsd   96(%rsp), %xmm3                /* alpha */
        xor     %eax, %eax
.Lupd:
        cmp     %rcx, %rax
        jge     .Lupd_end
        movsd   (%rdx,%rax,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   (%rsi,%rax,8), %xmm0
        movsd   %xmm0, (%rsi,%rax,8)
        movsd   (%r8,%rax,8), %xmm0
        mulsd   %xmm3, %xmm0
        movsd   (%rdi,%rax,8), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdi,%rax,8)
        inc     %rax
        jmp     .Lupd
.Lupd_end:

        /* rr_new = dot(r, r) */
        DOT     48(%rsp), 48(%rsp)
        movsd   %xmm0, 104(%rsp)               /* rr_new */

        /* beta = rr_new / rr */
        movapd  %xmm0, %xmm3
        divsd   80(%rsp), %xmm3
        movsd   %xmm3, 96(%rsp)                /* beta */

        /* rr = rr_new */
        movsd   104(%rsp), %xmm0
        movsd   %xmm0, 80(%rsp)

        /* p = r + beta*p */
        mov     72(%rsp), %rcx
        mov     48(%rsp), %rdi                 /* r */
        mov     56(%rsp), %rdx                 /* p */
        movsd   96(%rsp), %xmm3                /* beta */
        xor     %eax, %eax
.Lpup:
        cmp     %rcx, %rax
        jge     .Lpup_end
        movsd   (%rdx,%rax,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   (%rdi,%rax,8), %xmm0
        movsd   %xmm0, (%rdx,%rax,8)
        inc     %rax
        jmp     .Lpup
.Lpup_end:

        incq    88(%rsp)
        jmp     .Lmain

.Lfinish:
        movsd   80(%rsp), %xmm0
        add     $112, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
