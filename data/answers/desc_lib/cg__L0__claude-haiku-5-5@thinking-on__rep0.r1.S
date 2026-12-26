/* x86-64 GNU as (AT&T) implementation of the CG solver for the 7-point
   Laplacian-like operator on an nx*ny*nz grid. No calls are made.
   Floating-point operation order follows the reference C code. */

        .text
        .globl  cg
        .type   cg, @function

cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $160, %rsp

        /* Frame layout (offsets from %rsp):
           0 NX, 8 NY, 16 NZ, 24 N, 32 ITERS, 40 B, 48 X, 56 R, 64 P, 72 Q,
           80 SI (ny*nz*8), 88 SJ (nz*8), 96 NX-1, 104 NY-1, 112 NZ-1,
           120 SRC, 128 PHASE (0 = initial apply, 1 = iteration apply),
           136 IT, 144 RR, 152 ALPHA */

        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 32(%rsp)
        mov     %r8, 40(%rsp)
        mov     %r9, 48(%rsp)

        /* n = nx*ny*nz */
        mov     0(%rsp), %rax
        imul    8(%rsp), %rax
        imul    16(%rsp), %rax
        mov     %rax, 24(%rsp)

        /* work pointers: r = work, p = work + n, q = work + 2n */
        mov     %rax, %rcx
        shl     $3, %rcx
        mov     216(%rsp), %rdx         /* 7th argument: work */
        mov     %rdx, 56(%rsp)
        lea     (%rdx,%rcx,1), %rsi
        mov     %rsi, 64(%rsp)
        lea     (%rsi,%rcx,1), %rdi
        mov     %rdi, 72(%rsp)

        /* strides in bytes */
        mov     8(%rsp), %rax
        imul    16(%rsp), %rax
        shl     $3, %rax
        mov     %rax, 80(%rsp)          /* SI = ny*nz*8 */
        mov     16(%rsp), %rax
        shl     $3, %rax
        mov     %rax, 88(%rsp)          /* SJ = nz*8 */

        /* boundary limits */
        mov     0(%rsp), %rax
        dec     %rax
        mov     %rax, 96(%rsp)
        mov     8(%rsp), %rax
        dec     %rax
        mov     %rax, 104(%rsp)
        mov     16(%rsp), %rax
        dec     %rax
        mov     %rax, 112(%rsp)

        /* first apply: q = A*x */
        mov     48(%rsp), %rax
        mov     %rax, 120(%rsp)         /* SRC = x */
        movq    $0, 128(%rsp)           /* PHASE = 0 */
        movq    $0, 136(%rsp)           /* IT = 0 */

top:
        /* ---- apply(SRC -> Q) ---- */
        mov     120(%rsp), %r13         /* U */
        mov     72(%rsp), %r14          /* V */
        xor     %r8d, %r8d              /* i = 0 */
ai_loop:
        cmp     0(%rsp), %r8
        jge     ai_done
        xor     %r9d, %r9d              /* j = 0 */
aj_loop:
        cmp     8(%rsp), %r9
        jge     aj_done
        xor     %r10d, %r10d            /* k = 0 */
ak_loop:
        cmp     16(%rsp), %r10
        jge     ak_done

        /* r11 = (((i*ny)+j)*nz + k) * 8 */
        mov     %r8, %r11
        imul    8(%rsp), %r11
        add     %r9, %r11
        imul    16(%rsp), %r11
        add     %r10, %r11
        shl     $3, %r11

        /* s = 6*u[c] */
        movsd   (%r13,%r11,1), %xmm0
        mulsd   .Lsix(%rip), %xmm0

        /* if (i > 0) s -= u[c - SI] */
        cmpq    $0, %r8
        je      .Lim0
        mov     %r11, %rax
        sub     80(%rsp), %rax
        subsd   (%r13,%rax,1), %xmm0
.Lim0:
        /* if (i < nx-1) s -= u[c + SI] */
        cmp     96(%rsp), %r8
        jge     .Lip0
        mov     %r11, %rax
        add     80(%rsp), %rax
        subsd   (%r13,%rax,1), %xmm0
.Lip0:
        /* if (j > 0) s -= u[c - SJ] */
        cmpq    $0, %r9
        je      .Ljm0
        mov     %r11, %rax
        sub     88(%rsp), %rax
        subsd   (%r13,%rax,1), %xmm0
.Ljm0:
        /* if (j < ny-1) s -= u[c + SJ] */
        cmp     104(%rsp), %r9
        jge     .Ljp0
        mov     %r11, %rax
        add     88(%rsp), %rax
        subsd   (%r13,%rax,1), %xmm0
.Ljp0:
        /* if (k > 0) s -= u[c - 1] */
        cmpq    $0, %r10
        je      .Lkm0
        lea     -8(%r11), %rax
        subsd   (%r13,%rax,1), %xmm0
.Lkm0:
        /* if (k < nz-1) s -= u[c + 1] */
        cmp     112(%rsp), %r10
        jge     .Lkp0
        lea     8(%r11), %rax
        subsd   (%r13,%rax,1), %xmm0
.Lkp0:
        movsd   %xmm0, (%r14,%r11,1)

        inc     %r10
        jmp     ak_loop
ak_done:
        inc     %r9
        jmp     aj_loop
aj_done:
        inc     %r8
        jmp     ai_loop
ai_done:

        /* ---- dispatch after apply ---- */
        cmpq    $0, 128(%rsp)
        jne     iter_body

        /* initial phase: r = b - q, p = r, rr = dot(r, r) */
        mov     40(%rsp), %rsi          /* b */
        mov     56(%rsp), %rdi          /* r */
        mov     64(%rsp), %rdx          /* p */
        mov     72(%rsp), %rcx          /* q */
        mov     24(%rsp), %r15          /* n */
        xor     %eax, %eax
init_loop:
        cmp     %r15, %rax
        jge     init_done
        movsd   (%rsi,%rax,8), %xmm0
        subsd   (%rcx,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        movsd   %xmm0, (%rdx,%rax,8)
        inc     %rax
        jmp     init_loop
init_done:
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
init_dot:
        cmp     %r15, %rax
        jge     init_dot_done
        movsd   (%rdi,%rax,8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        jmp     init_dot
init_dot_done:
        movsd   %xmm0, 144(%rsp)        /* rr */
        cmpq    $0, 32(%rsp)
        je      ret_rr

        /* switch to applying A to p for the iterations */
        mov     64(%rsp), %rax
        mov     %rax, 120(%rsp)         /* SRC = p */
        movq    $1, 128(%rsp)           /* PHASE = 1 */
        jmp     top

iter_body:
        /* d = dot(p, q) */
        xorpd   %xmm0, %xmm0
        mov     64(%rsp), %rsi          /* p */
        mov     72(%rsp), %rcx          /* q */
        mov     24(%rsp), %r15          /* n */
        xor     %eax, %eax
dpq_loop:
        cmp     %r15, %rax
        jge     dpq_done
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   (%rcx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        jmp     dpq_loop
dpq_done:
        /* alpha = rr / d */
        movsd   144(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 152(%rsp)
        movapd  %xmm1, %xmm2            /* alpha in xmm2 */

        /* x += alpha*p ; r -= alpha*q */
        mov     48(%rsp), %rdi          /* x */
        mov     56(%rsp), %rdx          /* r */
        xor     %eax, %eax
axr_loop:
        cmp     %r15, %rax
        jge     axr_done
        movsd   (%rsi,%rax,8), %xmm0    /* p[i] */
        mulsd   %xmm2, %xmm0            /* alpha*p[i] */
        addsd   (%rdi,%rax,8), %xmm0    /* x[i] + alpha*p[i] */
        movsd   %xmm0, (%rdi,%rax,8)
        movsd   (%rcx,%rax,8), %xmm0    /* q[i] */
        mulsd   %xmm2, %xmm0            /* alpha*q[i] */
        movsd   (%rdx,%rax,8), %xmm3    /* r[i] */
        subsd   %xmm0, %xmm3
        movsd   %xmm3, (%rdx,%rax,8)
        inc     %rax
        jmp     axr_loop
axr_done:
        /* rr_new = dot(r, r) */
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
dr_loop:
        cmp     %r15, %rax
        jge     dr_done
        movsd   (%rdx,%rax,8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        jmp     dr_loop
dr_done:
        /* beta = rr_new / rr ; rr = rr_new */
        movapd  %xmm0, %xmm2
        divsd   144(%rsp), %xmm2
        movsd   %xmm0, 144(%rsp)

        /* p = r + beta*p */
        xor     %eax, %eax
pu_loop:
        cmp     %r15, %rax
        jge     pu_done
        movsd   (%rsi,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rdx,%rax,8), %xmm0
        movsd   %xmm0, (%rsi,%rax,8)
        inc     %rax
        jmp     pu_loop
pu_done:
        incq    136(%rsp)
        mov     136(%rsp), %rax
        cmp     32(%rsp), %rax
        jl      top

ret_rr:
        movsd   144(%rsp), %xmm0
        add     $160, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   cg, .-cg

        .section .rodata
        .align  8
.Lsix:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
