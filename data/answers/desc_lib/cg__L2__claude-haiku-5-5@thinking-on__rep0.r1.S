/* x86-64 System V implementation of iters steps of CG for the 3D 7-point
   Laplacian with zero Dirichlet boundary. Scalar SSE2 code, no calls.

   Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 8(%rsp)=work
   Work layout: r = work[0..N), p = work[N..2N), q = work[2N..3N)

   A single stencil block computes dst = A*src, with src/dst kept in
   r12/r13. Phase 0 uses it for q = A*x0 and sets r0 = b - q, p0 = r0.
   Phase 1 is one CG iteration, which uses it for q = A*p.

   Guard: if r^T r becomes exactly 0, the iteration has converged, so the
   loop stops early (this avoids 0/0 in alpha) and returns 0.  */

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .text
    .globl cg
    .type cg, @function
cg:
    mov 8(%rsp), %r10              /* work pointer (7th argument) */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    mov %rdi, %r14                 /* nx */
    mov %rsi, %r15                 /* ny */
    mov %rdx, %rbx                 /* nz */
    mov %r15, %rbp
    imul %rbx, %rbp                /* rbp = ny*nz, stride for i */
    mov %rbp, %rax
    imul %r14, %rax                /* rax = N = nx*ny*nz */

    mov %rax, 0(%rsp)              /* N */
    mov %rcx, 8(%rsp)              /* iters */
    mov %r8, 16(%rsp)              /* b */
    mov %r9, 24(%rsp)              /* x */
    mov %r10, 32(%rsp)             /* r = work */
    lea (%r10,%rax,8), %r11        /* p = work + N */
    mov %r11, 40(%rsp)
    lea (%r11,%rax,8), %r11        /* q = work + 2N */
    mov %r11, 48(%rsp)
    movq $0, 64(%rsp)              /* phase = 0 */
    movq $0, 72(%rsp)              /* m = 0 */

    mov 24(%rsp), %r12             /* S = x */
    mov 48(%rsp), %r13             /* D = q */

/* ---------------- stencil: D = A * S ---------------- */
.Ltop:
    movsd .Lsix(%rip), %xmm15
    xor %r10, %r10                 /* i = 0 */
.Li:
    xor %r11, %r11                 /* j = 0 */
.Lj:
    mov %r10, %rax
    imul %r15, %rax
    add %r11, %rax
    imul %rbx, %rax                /* rax = (i*ny + j)*nz */
    xor %rcx, %rcx                 /* k = 0 */
.Lk:
    lea (%rax,%rcx), %rdx          /* c = index of (i,j,k) */
    movsd (%r12,%rdx,8), %xmm0
    mulsd %xmm15, %xmm0            /* 6*u[c] */

    /* k-1 neighbour, exists if k > 0 */
    test %rcx, %rcx
    jz .Lk_p
    subsd -8(%r12,%rdx,8), %xmm0
.Lk_p:
    /* k+1 neighbour, exists if k < nz-1 */
    lea 1(%rcx), %rsi
    cmp %rbx, %rsi
    jae .Lj_m
    subsd 8(%r12,%rdx,8), %xmm0

.Lj_m:
    /* j-1 neighbour, exists if j > 0, index c - nz */
    test %r11, %r11
    jz .Lj_p
    mov %rdx, %rsi
    sub %rbx, %rsi
    subsd (%r12,%rsi,8), %xmm0
.Lj_p:
    /* j+1 neighbour, exists if j < ny-1, index c + nz */
    lea 1(%r11), %rsi
    cmp %r15, %rsi
    jae .Li_m
    lea (%rdx,%rbx), %rsi
    subsd (%r12,%rsi,8), %xmm0

.Li_m:
    /* i-1 neighbour, exists if i > 0, index c - ny*nz */
    test %r10, %r10
    jz .Li_p
    mov %rdx, %rsi
    sub %rbp, %rsi
    subsd (%r12,%rsi,8), %xmm0
.Li_p:
    /* i+1 neighbour, exists if i < nx-1, index c + ny*nz */
    lea 1(%r10), %rsi
    cmp %r14, %rsi
    jae .Lstore
    lea (%rdx,%rbp), %rsi
    subsd (%r12,%rsi,8), %xmm0

.Lstore:
    movsd %xmm0, (%r13,%rdx,8)
    inc %rcx
    cmp %rbx, %rcx
    jb .Lk
    inc %r11
    cmp %r15, %r11
    jb .Lj
    inc %r10
    cmp %r14, %r10
    jb .Li

/* ---------------- dispatch ---------------- */
    cmpq $0, 64(%rsp)
    jne .Lphase1

/* Phase 0: q = A x0 is in q. Set r = b - q, p = r, rr = r.r */
    mov 16(%rsp), %rsi             /* b */
    mov 32(%rsp), %rdi             /* r */
    mov 40(%rsp), %r8              /* p */
    mov 48(%rsp), %r9              /* q */
    mov 0(%rsp), %r10              /* N */
    xorpd %xmm1, %xmm1
    xor %rdx, %rdx
.Lp0:
    movsd (%rsi,%rdx,8), %xmm0
    subsd (%r9,%rdx,8), %xmm0
    movsd %xmm0, (%rdi,%rdx,8)
    movsd %xmm0, (%r8,%rdx,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    inc %rdx
    cmp %r10, %rdx
    jb .Lp0
    movsd %xmm1, 56(%rsp)          /* rr */
    movq $1, 64(%rsp)              /* phase = 1 */
    mov 40(%rsp), %r12             /* S = p */
    mov 48(%rsp), %r13             /* D = q */
    mov 72(%rsp), %rax
    cmp 8(%rsp), %rax
    jae .Ldone
    jmp .Ltop

/* Phase 1: q = A p is in q. One CG iteration. */
.Lphase1:
    /* pq = p.q */
    xorpd %xmm1, %xmm1
    xor %rdx, %rdx
    mov 40(%rsp), %r8              /* p */
    mov 48(%rsp), %r9              /* q */
    mov 0(%rsp), %r10              /* N */
.Lpq:
    movsd (%r8,%rdx,8), %xmm0
    mulsd (%r9,%rdx,8), %xmm0
    addsd %xmm0, %xmm1
    inc %rdx
    cmp %r10, %rdx
    jb .Lpq

    /* if rr == 0, already converged: stop and return 0 */
    movsd 56(%rsp), %xmm2          /* rr */
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je .Ldone

    /* alpha = rr / pq */
    divsd %xmm1, %xmm2             /* xmm2 = rr / pq */
    movsd %xmm2, 80(%rsp)          /* alpha */

    /* x += alpha p; r -= alpha q; rnew = r.r */
    xorpd %xmm1, %xmm1
    xor %rdx, %rdx
    mov 24(%rsp), %rsi             /* x */
    mov 32(%rsp), %rdi             /* r */
    mov 40(%rsp), %r8              /* p */
    mov 48(%rsp), %r9              /* q */
    mov 0(%rsp), %r10              /* N */
.Lup:
    movsd (%r8,%rdx,8), %xmm0
    mulsd %xmm2, %xmm0             /* alpha*p */
    movsd (%rsi,%rdx,8), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rsi,%rdx,8)     /* x updated */

    movsd (%r9,%rdx,8), %xmm0
    mulsd %xmm2, %xmm0             /* alpha*q */
    movsd (%rdi,%rdx,8), %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, (%rdi,%rdx,8)     /* r updated */
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1             /* rnew accumulates r^2 */
    inc %rdx
    cmp %r10, %rdx
    jb .Lup

    /* beta = rnew / rr */
    movsd 56(%rsp), %xmm5          /* rr */
    movapd %xmm1, %xmm4
    divsd %xmm5, %xmm4             /* xmm4 = rnew / rr = beta */
    movsd %xmm1, 56(%rsp)         /* rr = rnew */

    /* p = r + beta p */
    xor %rdx, %rdx
    mov 40(%rsp), %r8              /* p */
    mov 32(%rsp), %rdi             /* r */
    mov 0(%rsp), %r10              /* N */
.Lpu:
    movsd (%r8,%rdx,8), %xmm0
    mulsd %xmm4, %xmm0
    addsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, (%r8,%rdx,8)
    inc %rdx
    cmp %r10, %rdx
    jb .Lpu

    /* next iteration */
    incq 72(%rsp)
    mov 72(%rsp), %rax
    cmp 8(%rsp), %rax
    jb .Ltop

/* ---------------- return ---------------- */
.Ldone:
    movsd 56(%rsp), %xmm0          /* return r_iters^T r_iters */
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
