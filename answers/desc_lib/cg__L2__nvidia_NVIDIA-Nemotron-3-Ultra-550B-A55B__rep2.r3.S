.section .rodata
.align 8
six:    .double 6.0

.text
.globl cg
.type cg, @function
cg:
    /* Load 7th argument (work) before pushing */
    movq    8(%rsp), %r10            /* work */

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate stack slots for rTr and rTr_new (16 bytes) */
    subq    $16, %rsp                /* (%rsp) = rTr, 8(%rsp) = rTr_new */

    /* Save arguments in callee-saved registers */
    movq    %rdi, %rbx               /* nx */
    movq    %rsi, %rbp               /* ny */
    movq    %rdx, %r12               /* nz */
    movq    %rcx, %r13               /* iters */
    movq    %r8, %r14                /* b */
    movq    %r9, %r15                /* x */

    /* Compute stride_i_bytes = ny * nz * 8 */
    movq    %rbp, %rax
    mulq    %r12                     /* rax = ny * nz */
    salq    $3, %rax                 /* *8 */
    movq    %rax, %r11               /* stride_i_bytes */

    /* Compute N = nx * ny * nz (in elements) */
    movq    %rbx, %rax
    mulq    %r12                     /* rax = nx * nz */
    mulq    %rbp                     /* rax = nx * ny * nz = N (elements) */
    /* Keep N in %rax for now */

    /* Set up work pointers */
    movq    %r10, %r8                /* r_base = work */
    leaq    (%r8,%rax,8), %r9        /* p_base = work + N*8 */
    leaq    (%r9,%rax,8), %r10       /* Ap_base = work + 2*N*8 */

    /* ------------------------------------------------------------------ */
    /* STENCIL macro: computes 7-point Laplacian                         */
    /* Input:  %rsi = input base, %rdi = output base                     */
    /* Uses:   %rbx=nx, %rbp=ny, %r12=nz, %r11=stride_i_bytes           */
    /* Clobbers: %rax, %rcx, %rdx, %r8, %r9, %r10, %rsi, %rdi, %xmm0, %xmm7 */
    /* ------------------------------------------------------------------ */
    .macro STENCIL
        movsd   six(%rip), %xmm7
        movq    %rsi, %r8
        movq    %rdi, %r9
        xorq    %rcx, %rcx            /* i = 0 */
    1:  /* i_loop */
        xorq    %rdx, %rdx            /* j = 0 */
    2:  /* j_loop */
        leaq    (,%r12,8), %rax       /* %rax = stride_j_bytes = nz*8 */
        xorq    %r10, %r10            /* k = 0 */
    3:  /* k_loop */
        movsd   (%r8), %xmm0
        mulsd   %xmm7, %xmm0          /* 6*center */

        /* i-1 */
        testq   %rcx, %rcx
        jz      4f
        movq    %r8, %rsi
        subq    %r11, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
    4:
        /* i+1 */
        movq    %rbx, %rsi
        decq    %rsi
        cmpq    %rcx, %rsi
        jge     5f
        movq    %r8, %rsi
        addq    %r11, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
    5:
        /* j-1 */
        testq   %rdx, %rdx
        jz      6f
        movq    %r8, %rsi
        subq    %rax, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
    6:
        /* j+1 */
        movq    %rbp, %rsi
        decq    %rsi
        cmpq    %rdx, %rsi
        jge     7f
        movq    %r8, %rsi
        addq    %rax, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
    7:
        /* k-1 */
        testq   %r10, %r10
        jz      8f
        movq    %r8, %rsi
        subq    $8, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
    8:
        /* k+1 */
        movq    %r12, %rsi
        decq    %rsi
        cmpq    %r10, %rsi
        jge     9f
        movq    %r8, %rsi
        addq    $8, %rsi
        movsd   (%rsi), %xmm1
        subsd   %xmm1, %xmm0
    9:
        movsd   %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        incq    %r10
        cmpq    %r12, %r10
        jl      3b
        /* next j */
        incq    %rdx
        cmpq    %rbp, %rdx
        jl      2b
        /* next i */
        incq    %rcx
        cmpq    %rbx, %rcx
        jl      1b
    .endm

    /* ------------------------------------------------------------------ */
    /* RECOMPUTE_N macro: computes N = nx*ny*nz into %rax                  */
    /* ------------------------------------------------------------------ */
    .macro RECOMPUTE_N
        movq    %rbx, %rax
        mulq    %r12
        mulq    %rbp
    .endm

    /* ------------------------------------------------------------------ */
    /* Compute initial r = b - A*x                                        */
    /* ------------------------------------------------------------------ */
    /* A*x -> Ap_base (%r10) */
    pushq   %r8
    pushq   %r9
    pushq   %r10
    movq    %r15, %rsi                /* input = x */
    movq    %r10, %rdi                /* output = Ap_base */
    STENCIL
    popq    %r10
    popq    %r9
    popq    %r8

    /* r = b - Ap (vectorized) */
    RECOMPUTE_N
    movq    %r14, %rsi                /* b */
    movq    %r10, %rdi                /* Ap */
    movq    %r8, %rdx                 /* r (output) */
    movq    %rax, %rcx                /* N (elements) */
    shrq    $2, %rcx                  /* number of 4-double chunks */
    jz      1f
    vxorpd  %ymm0, %ymm0, %ymm0
0:  vmovupd (%rsi), %ymm1             /* load b */
    vmovupd (%rdi), %ymm2             /* load Ap */
    vsubpd  %ymm2, %ymm1, %ymm1       /* b - Ap */
    vmovupd %ymm1, (%rdx)             /* store r */
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rdx
    decq    %rcx
    jnz     0b
1:  andq    $3, %rax                  /* remainder */
    jz      2f
    movq    %rax, %rcx
    movq    %r14, %rsi
    movq    %r10, %rdi
    movq    %r8, %rdx
2:  movsd   (%rsi), %xmm0
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    decq    %rcx
    jnz     2b

    /* p = r (copy) */
    RECOMPUTE_N
    movq    %r8, %rsi                 /* r_base */
    movq    %r9, %rdi                 /* p_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    jz      3f
0:  vmovupd (%rsi), %ymm0             /* r */
    vmovupd %ymm0, (%rdi)             /* p */
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
3:  andq    $3, %rax
    jz      4f
    movq    %rax, %rcx
    movq    %r8, %rsi
    movq    %r9, %rdi
4:  movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     4b

    /* rTr = dot(r, r) */
    RECOMPUTE_N
    movq    %r8, %rsi                 /* r_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    jz      5f
0:  vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     0b
    /* horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
5:  andq    $3, %rax
    jz      6f
    movq    %rax, %rcx
    movq    %r8, %rsi
    vxorpd  %xmm1, %xmm1, %xmm1
6:  movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rsi
    decq    %rcx
    jnz     6b
    addsd   %xmm1, %xmm0
    /* rTr now in xmm0 */
    movsd   %xmm0, (%rsp)             /* store rTr */

    /* ------------------------------------------------------------------ */
    /* Main iteration loop                                                */
    /* ------------------------------------------------------------------ */
    testq   %r13, %r13                /* iters */
    jz      .Lreturn

.Liter_loop:
    /* Ap = A*p */
    pushq   %r8
    pushq   %r9
    pushq   %r10
    movq    %r9, %rsi                 /* p_base */
    movq    %r10, %rdi                /* Ap_base */
    STENCIL
    popq    %r10
    popq    %r9
    popq    %r8

    /* pAp = dot(p, Ap) */
    RECOMPUTE_N
    movq    %r9, %rsi                 /* p_base */
    movq    %r10, %rdi                /* Ap_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    jz      7f
0:  vmovupd (%rsi), %ymm1             /* p */
    vmovupd (%rdi), %ymm2             /* Ap */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
7:  andq    $3, %rax
    jz      8f
    movq    %rax, %rcx
    movq    %r9, %rsi
    movq    %r10, %rdi
    vxorpd  %xmm1, %xmm1, %xmm1
8:  movsd   (%rsi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     8b
    addsd   %xmm1, %xmm0              /* pAp in xmm0 */

    /* alpha = rTr / pAp */
    movsd   (%rsp), %xmm1             /* rTr */
    divsd   %xmm0, %xmm1              /* alpha in xmm1 */
    vbroadcastsd %xmm1, %ymm1         /* broadcast alpha */

    /* x += alpha * p */
    RECOMPUTE_N
    movq    %r9, %rsi                 /* p_base */
    movq    %r15, %rdi                /* x_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    jz      9f
0:  vmovupd (%rsi), %ymm0             /* p */
    vmulpd  %ymm1, %ymm0, %ymm0       /* alpha * p */
    vaddpd  (%rdi), %ymm0, %ymm0      /* + x */
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
9:  andq    $3, %rax
    jz      10f
    movq    %rax, %rcx
    movq    %r9, %rsi
    movq    %r15, %rdi
10: movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rdi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     10b

    /* r -= alpha * Ap */
    RECOMPUTE_N
    movq    %r10, %rsi                /* Ap_base */
    movq    %r8, %rdi                 /* r_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    jz      11f
0:  vmovupd (%rsi), %ymm0             /* Ap */
    vmulpd  %ymm1, %ymm0, %ymm0       /* alpha * Ap */
    vmovupd (%rdi), %ymm2             /* load r */
    vsubpd  %ymm0, %ymm2, %ymm2       /* r - alpha*Ap */
    vmovupd %ymm2, (%rdi)             /* store r */
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
11: andq    $3, %rax
    jz      12f
    movq    %rax, %rcx
    movq    %r10, %rsi
    movq    %r8, %rdi
12: movsd   (%rdi), %xmm0             /* r */
    movsd   (%rsi), %xmm2             /* Ap */
    mulsd   %xmm1, %xmm2              /* alpha*Ap */
    subsd   %xmm2, %xmm0              /* r - alpha*Ap */
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     12b

    /* rTr_new = dot(r, r) */
    RECOMPUTE_N
    movq    %r8, %rsi                 /* r_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    jz      13f
0:  vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     0b
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
13: andq    $3, %rax
    jz      14f
    movq    %rax, %rcx
    movq    %r8, %rsi
    vxorpd  %xmm1, %xmm1, %xmm1
14: movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rsi
    decq    %rcx
    jnz     14b
    addsd   %xmm1, %xmm0              /* rTr_new in xmm0 */
    movsd   %xmm0, 8(%rsp)            /* store rTr_new */

    /* beta = rTr_new / rTr */
    movsd   (%rsp), %xmm2             /* rTr */
    divsd   %xmm2, %xmm0              /* beta in xmm0 */
    vbroadcastsd %xmm0, %ymm0         /* broadcast beta */

    /* p = r + beta * p */
    RECOMPUTE_N
    movq    %r8, %rsi                 /* r_base */
    movq    %r9, %rdi                 /* p_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    jz      15f
0:  vmovupd (%rdi), %ymm1             /* p */
    vmulpd  %ymm0, %ymm1, %ymm1       /* beta * p */
    vaddpd  (%rsi), %ymm1, %ymm1      /* + r */
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
15: andq    $3, %rax
    jz      16f
    movq    %rax, %rcx
    movq    %r8, %rsi
    movq    %r9, %rdi
16: movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rsi), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     16b

    /* rTr = rTr_new */
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, (%rsp)

    /* Decrement iters and loop */
    decq    %r13
    jnz     .Liter_loop

.Lreturn:
    /* Return rTr in xmm0 */
    movsd   (%rsp), %xmm0

    /* Restore stack and callee-saved registers */
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cg, .-cg
