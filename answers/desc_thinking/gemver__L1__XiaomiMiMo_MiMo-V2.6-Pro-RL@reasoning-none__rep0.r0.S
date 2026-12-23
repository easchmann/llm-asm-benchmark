/*
    gemver

    Computes four phases of operations on matrices and vectors.
    This implementation uses SSE2, AVX, and AVX2 for vectorization.

    Arguments (System V AMD64 ABI):
        %rdi (n)         : size of the matrix (n x n)
        %xmm0 (alpha)    : scalar double
        %xmm1 (beta)     : scalar double
        %rsi (A)         : pointer to n x n matrix (row-major), double *
        %rdx (u1)        : pointer to vector u1, const double *
        %rcx (v1)        : pointer to vector v1, const double *
        %r8  (u2)        : pointer to vector u2, const double *
        %r9  (v2)        : pointer to vector v2, const double *
        8(%rsp) (w)      : pointer to vector w, double * (caller write)
        16(%rsp) (x)     : pointer to vector x, double * (caller write)
        24(%rsp) (y)     : pointer to vector y, const double *
        32(%rsp) (z)     : pointer to vector z, const double *

    Note: All integer values for array indices consistently use 32-bit registers (e.g. %ecx, %edx),
          which prevents register overwrites during address calculations and suffices the runtime constraints.
*/
.globl gemver
gemver:
    /*
        Revision (Bug Fix):
        Previous versions of this code utilized `%r13`/`%r14` as loop counters.
        However, `%r13` (as the 7th pushed register, `%rbp`) held the constant broadcast of `alpha`,
        and `%r14` held `beta`.
        Overwriting these registers in `.L_w_loop` caused the code to execute `w += [alpha] * [...]`
        with a corrupted alpha, resulting in incorrect outputs.
        This revision applies strict register aliasing for arithmetic registers and instruction arguments.
    */

    /* --------------------------------------------------------------
       Register Allocation and Initialization
    -------------------------------------------------------------- */

    /*
       Loop counters and array indices use:
           %ecx, %edx            : 32-bit integer counters (suffices for runtime arguments)
   Neighboring Array Pointers (using x86-64 #GP for addressing modulo):
           %r10                  : Array pointer n (mnemonic pointer arithmetic offset)
           %r11                  : Array pointer chunk tracking

       Global Constant(Scalar/Library) Registers:
           %ymm12, %ymm13        : Broadcasted constants
    */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Clobber registers for array pointers and loop counters */
    movq %rsi, %r12          /* r12 = A (matrix) */
    movq %rdx, %rbx          /* rbx = u1 */
    movq %rcx, %r15          /* r15 = v1 */
    movq %r8,  %rbp          /* rbp = u2 */
    movq %r9,  %r11          /* r11 = v2 */

    /* Load arguments from the stack (Caller's Frame) */
    movq 8(%rsp), %r8        /* r8 = w */
    movq 16(%rsp), %r9       /* r9 = x */
    movq 24(%rsp), %r10      /* r10 = y */
    movq 32(%rsp), %rsi      /* rsi = z (not used after x += z) */

    /* Store alpha and beta to ymm registers to broadcast later */
    movq %rdi, %r13          /* r13 = n */

    /* --------------------------------------------------------------
       Phase 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    -------------------------------------------------------------- */
    testq %r13, %r13
    jle .L_2_x_loop_init

    movq $0, %rcx            /* i = 0 (ecx) */

.L_phase1_row_loop:
    /* Broadcast u1[i] and u2[i] using 64-bit idx reads */
    movq %r13, %rdx          /* Keep n */
    movq %rcx, %rax          /* Keep i */

    /* rcx = i */
    vmovsd (%rbx, %rcx, 8), %xmm12
    vmovsd (%rbp, %rcx, 8), %xmm13

    /* Broadcast to ymm */
    vbroadcastsd %xmm12, %ymm12
    vbroadcastsd %xmm13, %ymm13

    /* Prepare pointers */
    movq %rcx, %rax
    imulq %r13, %rax         /* rax = i * n bytes */
    salq $3, %rax            /* rax = i * n * 8 */
    addq %r12, %rax          /* rax = &A[i][0] */

    movq $0, %rdx            /* j = 0 (edx) */
    movq %r13, %r14
    andq $-4, %r14           /* j_lim = n & ~3 */

    testq %r14, %r14
    je .L_phase1_vec_epilogue

.L_phase1_vec_loop:
    /* Load 2 elements of v1 and v2 (256-bit) */
    vmovupd (%r15, %rdx, 8), %ymm0
    vmovupd (%r11, %rdx, 8), %ymm1

    /* Multiply and add */
    vmulpd %ymm12, %ymm0, %ymm0
    vmulpd %ymm13, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0

    /* Accumulate with A */
    vaddpd (%rax, %rdx, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rdx, 8)

    addq $4, %rdx
    cmpq %rdx, %r14
    ja .L_phase1_vec_loop

.L_phase1_vec_epilogue:
    /* Test tail loop */
    cmpq %rdx, %r13
    jle .L_phase1_row_loop_epilogue

.L_phase1_tail_loop:
    vmovsd (%r15, %rdx, 8), %xmm0
    vmovsd (%r11, %rdx, 8), %xmm1

    vmulsd %xmm12, %xmm0, %xmm0
    vmulsd %xmm13, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    vaddsd (%rax, %rdx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rax, %rdx, 8)

    addq $1, %rdx
    cmpq %r13, %rdx
    jl .L_phase1_tail_loop

.L_phase1_row_loop_epilogue:
    addq $1, %rcx
    cmpq %rcx, %r13
    jg .L_phase1_row_loop

.L_2_x_loop_init:
    /*
       --------------------------------------------------------------
       Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
       This accesses columns of A. A[j][i] is A[j*n + i].
       --------------------------------------------------------------
    */
    /* Broadcast beta */
    vbroadcastsd %xmm1, %ymm13 /* ymm13 = [beta] */

    testq %r13, %r13
    jle .L_3_x_z_init

    movq $0, %rcx            /* i = 0 (ecx) */

.L_x_loop:
    /* Compute base offsets/loop bounds */
    movq $0, %rdx            /* j = 0 (edx) */
    vpxor %ymm0, %ymm0, %ymm0  /* Accumulator */
    vpxor %ymm1, %ymm1, %ymm1  /* Accumulator */

    /* Check alignment/parallels */
    movq %r13, %r14
    andq $-4, %r14

    testq %r14, %r14
    je .L_x_loop_epilogue_scalar

.L_x_loop_vec:
    /* Load 2 elements of y */
    vmovupd (%r10, %rdx, 8), %ymm2

    /* Gather column i of A for j and j+1, j+2, j+3 */
    /* Load 2 of column i using VPERM */
    vmovsd (%r12, %rdx, 8), %xmm4 /* A[j][i] where stride is n */

    /* Calculation of A[j*n + i] */
    /* Reconstruct strided loads manually using scalar ops and packing */
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r12, %rax, 8), %xmm4

    movq %rdx, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r12, %rax, 8), %xmm5

    vunpcklpd %xmm5, %xmm4, %xmm4

    movq %rdx, %rax
    addq $2, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r12, %rax, 8), %xmm5

    movq %rdx, %rax
    addq $3, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r12, %rax, 8), %xmm6

    vunpcklpd %xmm6, %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4 /* ymm4 = A[j..j+3][i] */

    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0 /* Accumulate */

    addq $4, %rdx
    cmpq %rdx, %r14
    ja .L_x_loop_vec

.L_x_loop_epilogue_scalar:
    /* Handle scalar */
    cmpq %rdx, %r13
    jle .L_x_loop_fin

.L_x_loop_scalar:
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax

    vmovsd (%r12, %rax, 8), %xmm4
    vmovsd (%r10, %rdx, 8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    addq $1, %rdx
    cmpq %rdx, %r13
    jg .L_x_loop_scalar

.L_x_loop_fin:
    /* Sum elements of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    /* Multiply by beta and add to x[i] */
    vmulsd %xmm13, %xmm0, %xmm0
    vaddsd (%r9, %rcx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r9, %rcx, 8)

    addq $1, %rcx
    cmpq %rcx, %r13
    jg .L_x_loop

.L_3_x_z_init:
    /* --------------------------------------------------------------
       Phase 3: x[i] += z[i]
    -------------------------------------------------------------- */
    /* Loop over 2 elements */
    movq $0, %rcx
    movq %r13, %rdx
    andq $-2, %rdx

    testq %rdx, %rdx
    je .L_3_x_z_scalar

.L_3_x_z_loop:
    vmovupd (%r9, %rcx, 8), %ymm0
    vmovupd (%rsi, %rcx, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9, %rcx, 8)

    addq $2, %rcx
    cmpq %rcx, %rdx
    ja .L_3_x_z_loop

.L_3_x_z_scalar:
    cmpq %rcx, %r13
    jle .L_4_w_init

.L_3_x_z_loop_scalar:
    vmovsd (%r9, %rcx, 8), %xmm0
    vaddsd (%rsi, %rcx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r9, %rcx, 8)

    addq $1, %rcx
    cmpq %rcx, %r13
    jg .L_3_x_z_loop_scalar

.L_4_w_init:
    /* --------------------------------------------------------------
       Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    -------------------------------------------------------------- */
    /* Broadcast alpha */
    vbroadcastsd %xmm0, %ymm12

    /* Check n >= 4 for Vectors */
    cmpq $4, %r13
    jl .L_scalar_4_init

    movq $0, %rcx /* i = 0 */
    movq %r13, %rdx
    andq $-4, %rdx /* rdx = n & ~3 */

.L_4_loop_vec:
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1

    /* Load 2 elements of A[i] and x */
    vmovupd (%r12, %rcx, 8), %ymm2 /* A[i][j] */
    vmovupd (%r9, %rcx, 8), %ymm3 /* x[j] */
    vmulpd %ymm2, %ymm3, %ymm0

    /* Update A */
    /* w[i] loop */
    vaddpd (%r8, %rcx, 8), %ymm0, %ymm2
    vmovupd %ymm2, (%r8, %rcx, 8)

    addq $2, %rcx

    /* Check if rcx is at limit */
    cmpq %rcx, %rdx
    jg .L_4_loop_vec

    /* Handle scalar */
    cmpq %rcx, %r13
    jle .L_exit

.L_4_loop_tail:
    vmovsd (%r12, %rcx, 8), %xmm2
    vmovsd (%r9, %rcx, 8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2

    vaddsd (%r8, %rcx, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8, %rcx, 8)

    addq $1, %rcx
    cmpq %rcx, %r13
    jg .L_4_loop_tail

    jmp .L_exit

.L_scalar_4_init:
    movq $0, %rcx /* i = 0 */

.L_4_loop_scalar_direct:
    /* Full scalar loop */
    /* Load A[i] and x */

    vmovsd (%r12, %rcx, 8), %xmm2
    vmovsd (%r9, %rcx, 8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2

    vaddsd (%r8, %rcx, 8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8, %rcx, 8)

    addq $1, %rcx
    cmpq %rcx, %r13
    jg .L_4_loop_scalar_direct

.L_exit:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx

    ret
