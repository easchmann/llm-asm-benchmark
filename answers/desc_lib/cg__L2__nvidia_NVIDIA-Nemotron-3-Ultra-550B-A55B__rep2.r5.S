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

    /* Load constant 6.0 into %xmm7 */
    movsd   six(%rip), %xmm7

    /* ------------------------------------------------------------------ */
    /* STENCIL macro: computes 7-point Laplacian                         */
    /* Input:  %rsi = input base, %rdi = output base                     */
    /* Uses:   %rbx=nx, %rbp=ny, %r12=nz, %r11=stride_i_bytes, %xmm7=6.0 */
    /* Clobbers: %rax, %rcx, %rdx, %r8, %r9, %r10, %rsi, %rdi, %xmm0, %xmm1 */
    /* ------------------------------------------------------------------ */
    .macro STENCIL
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
        decq    %rsi                  /* nx-1 */
        cmpq    %rsi, %rcx            /* i - (nx-1) */
        jge     5f                    /* skip if i >= nx-1 */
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
        decq    %rsi                  /* ny-1 */
        cmpq    %rsi, %rdx            /* j - (ny-1) */
        jge     7f                    /* skip if j >= ny-1 */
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
        decq    %rsi                  /* nz-1 */
        cmpq    %rsi, %r10            /* k - (nz-1) */
        jge     9f                    /* skip if k >= nz-1 */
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
    movq    %rax, %rcx
    shrq    $2, %rcx                  /* number of 4-double chunks */
    jz      .Lrem_r_init
.Lvec_r_init:
    vmovupd (%rsi), %ymm1             /* load b */
    vmovupd (%rdi), %ymm2             /* load Ap */
    vsubpd  %ymm2, %ymm1, %ymm1       /* b - Ap */
    vmovupd %ymm1, (%rdx)             /* store r */
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_r_init
.Lrem_r_init:
    andq    $3, %rax                  /* remainder */
    jz      .Ldone_r_init
    movq    %rax, %rcx
    /* pointers %rsi, %rdi, %rdx already advanced */
.Lscalar_r_init:
    movsd   (%rsi), %xmm0
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_r_init
.Ldone_r_init:

    /* p = r (copy) */
    RECOMPUTE_N
    movq    %r8, %rsi                 /* r_base */
    movq    %r9, %rdi                 /* p_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    jz      .Lrem_p_copy
.Lvec_p_copy:
    vmovupd (%rsi), %ymm0             /* r */
    vmovupd %ymm0, (%rdi)             /* p */
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lvec_p_copy
.Lrem_p_copy:
    andq    $3, %rax
    jz      .Ldone_p_copy
    movq    %rax, %rcx
.Lscalar_p_copy:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscalar_p_copy
.Ldone_p_copy:

    /* rTr = dot(r, r) */
    RECOMPUTE_N
    movq    %r8, %rsi                 /* r_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    jz      .Lrem_rTr_init
.Lvec_rTr_init:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvec_rTr_init
    /* horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lrem_rTr_init:
    andq    $3, %rax
    jz      .Ldone_rTr_init
    movq    %rax, %rcx
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_rTr_init:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_rTr_init
    addsd   %xmm1, %xmm0
.Ldone_rTr_init:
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
    jz      .Lrem_pAp
.Lvec_pAp:
    vmovupd (%rsi), %ymm1             /* p */
    vmovupd (%rdi), %ymm2             /* Ap */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lvec_pAp
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lrem_pAp:
    andq    $3, %rax
    jz      .Ldone_pAp
    movq    %rax, %rcx
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_pAp:
    movsd   (%rsi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscalar_pAp
    addsd   %xmm1, %xmm0              /* pAp in xmm0 */
.Ldone_pAp:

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
    jz      .Lrem_x_update
.Lvec_x_update:
    vmovupd (%rsi), %ymm0             /* p */
    vmulpd  %ymm1, %ymm0, %ymm0       /* alpha * p */
    vaddpd  (%rdi), %ymm0, %ymm0      /* + x */
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lvec_x_update
.Lrem_x_update:
    andq    $3, %rax
    jz      .Ldone_x_update
    movq    %rax, %rcx
.Lscalar_x_update:
    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rdi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscalar_x_update
.Ldone_x_update:

    /* r -= alpha * Ap */
    RECOMPUTE_N
    movq    %r10, %rsi                /* Ap_base */
    movq    %r8, %rdi                 /* r_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    jz      .Lrem_r_update
.Lvec_r_update:
    vmovupd (%rsi), %ymm0             /* Ap */
    vmulpd  %ymm1, %ymm0, %ymm0       /* alpha * Ap */
    vmovupd (%rdi), %ymm2             /* load r */
    vsubpd  %ymm0, %ymm2, %ymm2       /* r - alpha*Ap */
    vmovupd %ymm2, (%rdi)             /* store r */
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lvec_r_update
.Lrem_r_update:
    andq    $3, %rax
    jz      .Ldone_r_update
    movq    %rax, %rcx
.Lscalar_r_update:
    movsd   (%rdi), %xmm0             /* r */
    movsd   (%rsi), %xmm2             /* Ap */
    mulsd   %xmm1, %xmm2              /* alpha*Ap */
    subsd   %xmm2, %xmm0              /* r - alpha*Ap */
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscalar_r_update
.Ldone_r_update:

    /* rTr_new = dot(r, r) */
    RECOMPUTE_N
    movq    %r8, %rsi                 /* r_base */
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    jz      .Lrem_rTr_new
.Lvec_rTr_new:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvec_rTr_new
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lrem_rTr_new:
    andq    $3, %rax
    jz      .Ldone_rTr_new
    movq    %rax, %rcx
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_rTr_new:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_rTr_new
    addsd   %xmm1, %xmm0              /* rTr_new in xmm0 */
.Ldone_rTr_new:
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
    jz      .Lrem_p_update
.Lvec_p_update:
    vmovupd (%rdi), %ymm1             /* p */
    vmulpd  %ymm0, %ymm1, %ymm1       /* beta * p */
    vaddpd  (%rsi), %ymm1, %ymm1      /* + r */
    vmovupd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lvec_p_update
.Lrem_p_update:
    andq    $3, %rax
    jz      .Ldone_p_update
    movq    %rax, %rcx
.Lscalar_p_update:
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rsi), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscalar_p_update
.Ldone_p_update:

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
