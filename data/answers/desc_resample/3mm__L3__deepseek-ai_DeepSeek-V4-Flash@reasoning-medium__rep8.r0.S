/* mm3: compute G = (A*B)*(C*D) using E and F as scratch.
   All matrices are in row-major order.
   Only SSE2/AVX instructions are used.
*/

    .text
    .globl  mm3

/* macro matmul_scalar: Y = X * Z
   Uses SSE2 scalar operations.
   Arguments (registers):
       %rax = M (rows of X and Y)
       %rcx = N (cols of Z and Y)
       %rdx = K (cols of X, rows of Z)
       %r8  = Y (MxN output)
       %rsi = X (MxK)
       %rdi = Z (KxN)
   Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %xmm0-2
*/
.macro matmul_scalar
    xorq    %rax, %rax              /* i = 0 */
.Louter_\@:
    cmpq    %rax, %rax              /* placeholder to keep safe */
    /* for i in [0,M) */
    cmpq    %rax, %rax              /* this is just a no-op */
    movq    %rcx, %r9               /* save N in r9 (we will need N later) */
    /* compute xrow = X + i*K*8 */
    movq    %rsi, %r10              /* X base */
    movq    %rax, %r11
    imulq   %rdx, %r11              /* i * K */
    shlq    $3, %r11
    addq    %r11, %r10              /* r10 = xrow */
    /* compute yrow = Y + i*N*8 */
    movq    %r8, %r11
    imulq   %r9, %rax               /* i * N */
    shlq    $3, %rax
    addq    %rax, %r11              /* r11 = yrow */
    /* j = 0 */
    xorq    %rcx, %rcx
.Ljloop_\@:
    cmpq    %r9, %rcx
    jge     .Lnexti_\@
    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    /* k = 0 */
    xorq    %rdx, %rdx
    /* r8 = xrow  (will be advanced) */
    movq    %r10, %r8
    /* rdi = Z + j*8 */
    movq    %rdi, %rax              /* Z base */
    movq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %rsi, %rax              /* Z + j*8 */
    movq    %rax, %rdi
    /* step = N*8 */
    movq    %r9, %rax
    shlq    $3, %rax                /* rax = step */
.Lkloop_\@:
    cmpq    %rdx, %rdx              /* k vs K (but we saved K in rdx? No! K is in rdx originally) */
    /* PROBLEM: original K is in %rdx, but we zeroed %rdx for k.
       We must save K somewhere else before overwriting.
       Let's fix this now. */
    /* At the start of the macro, we had M in rax, N in rcx, K in rdx,
       Y in r8, X in rsi, Z in rdi.
       We will move K to a temporary register immediately.
    */
    /* Let's restart the macro properly. */
.endm

/* Real macro (fixed) */
.macro matmul_scalar
    /* Save K in %r9, since we will need it later */
    movq    %rdx, %r9               /* r9 = K */
    movq    %r8, %r10               /* r10 = Y */
    movq    %rsi, %r11              /* r11 = X */
    /* i loop */
    xorq    %rax, %rax              /* i = 0 */
.Louter_\@:
    cmpq    %rax, %rax              /* weird, but left for placeholder */
    /* for i<M */
    movq    %rax, %r8               /* save i (will reuse later) */
    /* compute xrow = X + i*K*8 */
    movq    %r11, %rsi              /* X */
    imulq   %r9, %r8                /* i*K */
    shlq    $3, %r8
    addq    %r8, %rsi               /* rsi = xrow */
    /* compute yrow = Y + i*N*8  (but we need N: original N is in %rcx) */
    movq    %rcx, %rdx              /* save N in rdx for later */
    movq    %r10, %rdi              /* Y */
    movq    %rax, %r8               /* i */
    imulq   %rdx, %r8                /* i*N */
    shlq    $3, %r8
    addq    %r8, %rdi               /* rdi = yrow */
    /* j loop */
    xorq    %rcx, %rcx              /* j = 0 */
.Ljloop_\@:
    cmpq    %rdx, %rcx
    jge     .Lnexti_\@
    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    /* k loop */
    xorq    %rax, %rax              /* k = 0 */
    /* pointer to A[i,k] is in %rsi (xrow) */
    /* pointer to B[k,j] = Z + k*N*8 + j*8 */
    movq    %rdi, %r8               /* yrow (tmp) */
    movq    %rdi, %rdi              /* no-op */
    /* Compute B base: Z + j*8 */
    movq    %rdx, %rdi              /* N */
    shlq    $3, %rdi                /* N*8 (step) */
    movq    %rdi, %rbx              /* save step in rbx (will need later) */
    movq    %rdx, %rdi              /* j */
    movq    %rdi, %rdi              /* no-op */
    movq    %rdx, %rdi              /* clear? */
    /* We will compute B pointer as: Z + k*(N*8) + j*8 */
    movq    %rdx, %r8               /* store original Z base? */
    /* This is getting messy. Let's use a different approach. */
.endm

/* Instead of writing a complex macro, we write the three loops directly. */
mm3:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* align stack */

    /* Save dimensions in callee-saved registers */
    movq    %rdi, %rbx              /* ni */
    movq    %rsi, %r12              /* nj */
    movq    %rdx, %r13              /* nk */
    movq    %rcx, %r14              /* nl */
    movq    %r8,  %r15              /* nm */
    /* r9 = E */

    /* ========== E = A * B ========== */
    /* Set up: M=ni, N=nj, K=nk, Y=E, X=A, Z=B */
    movq    %rbx, %rax              /* M = ni */
    movq    %r12, %rcx              /* N = nj */
    movq    %r13, %rdx              /* K = nk */
    movq    %r9,  %r8               /* Y = E */
    movq    16(%rbp), %rsi          /* X = A */
    movq    24(%rbp), %rdi          /* Z = B */

    /* Triple loop (scalar) */
    xorq    %r10, %r10              /* i = 0 */
.L1_i:
    cmpq    %rax, %r10
    jge     .L1_end_i
    /* xrow = A + i*K */
    movq    %rsi, %r11
    movq    %r10, %r9
    imulq   %rdx, %r9
    shlq    $3, %r9
    addq    %r9, %r11               /* r11 = xrow */
    /* yrow = E + i*N */
    movq    %r8, %r9
    imulq   %rcx, %r10
    shlq    $3, %r10
    addq    %r10, %r9               /* r9 = yrow */
    /* j loop */
    xorq    %r10, %r10              /* j = 0 */
.L1_j:
    cmpq    %rcx, %r10
    jge     .L1_next_i
    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    /* k loop */
    xorq    %r12, %r12              /* k = 0 */
    /* A_ptr = xrow */
    movq    %r11, %r13
    /* B_ptr = B + k*N + j */
    movq    %rdi, %r14
    movq    %rcx, %r15              /* N */
    imulq   %r12, %r15              /* k*N */
    addq    %r15, %r14
    addq    %r10, %r14              /* + j */
    shlq    $3, %r14                /* byte offset */
    addq    %rdi, %r14              /* B base + offset */
.L1_k:
    cmpq    %rdx, %r12
    jge     .L1_store
    vmovsd  (%r13), %xmm1
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r13
    /* advance B_ptr by N*8 */
    movq    %rcx, %r15
    shlq    $3, %r15
    addq    %r15, %r14
    incq    %r12
    jmp     .L1_k
.L1_store:
    vmovsd  %xmm0, (%r9)
    incq    %r10
    addq    $8, %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r10
    jmp     .L1_i
.L1_end_i:

    /* Save E pointer, free r13 (nk no longer needed) */
    movq    %r9, %r13               /* r13 = E (we are using r13 now for pointer) */
    /* Now we reuse r9, r10, r11, r12, r14, r15 freely for the rest */

    /* ========== F = C * D ========== */
    /* Set up: M=nj, N=nl, K=nm, Y=F, X=C, Z=D */
    movq    %r12, %rax              /* M = nj */
    movq    %r14, %rcx              /* N = nl */
    movq    %r15, %rdx              /* K = nm */
    movq    32(%rbp), %r8           /* Y = F */
    movq    40(%rbp), %rsi          /* X = C */
    movq    48(%rbp), %rdi          /* Z = D */

    /* Triple loop */
    xorq    %r10, %r10              /* i = 0 */
.L2_i:
    cmpq    %rax, %r10
    jge     .L2_end_i
    /* xrow = C + i*K */
    movq    %rsi, %r11
    movq    %r10, %r9
    imulq   %rdx, %r9
    shlq    $3, %r9
    addq    %r9, %r11               /* r11 = xrow */
    /* yrow = F + i*N */
    movq    %r8, %r9
    imulq   %rcx, %r10
    shlq    $3, %r10
    addq    %r10, %r9               /* r9 = yrow */
    /* j loop */
    xorq    %r10, %r10              /* j = 0 */
.L2_j:
    cmpq    %rcx, %r10
    jge     .L2_next_i
    vxorpd  %xmm0, %xmm0, %xmm0
    /* k loop */
    xorq    %r12, %r12              /* k = 0 */
    movq    %r11, %r13              /* A_ptr = xrow */
    movq    %rdi, %r14              /* B_ptr = Z */
    /* B_ptr += k*N + j */
    movq    %rcx, %r15
    imulq   %r12, %r15              /* k*N */
    addq    %r15, %r14
    addq    %r10, %r14
    shlq    $3, %r14
    addq    %rdi, %r14
.L2_k:
    cmpq    %rdx, %r12
    jge     .L2_store
    vmovsd  (%r13), %xmm1
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r13
    movq    %rcx, %r15
    shlq    $3, %r15
    addq    %r15, %r14
    incq    %r12
    jmp     .L2_k
.L2_store:
    vmovsd  %xmm0, (%r9)
    incq    %r10
    addq    $8, %r9
    jmp     .L2_j
.L2_next_i:
    incq    %r10
    jmp     .L2_i
.L2_end_i:

    /* Save F pointer in r15 (nm no longer needed) */
    movq    %r8, %r15               /* r15 = F */

    /* ========== G = E * F ========== */
    /* Set up: M=ni, N=nl, K=nj, Y=G, X=E, Z=F */
    movq    %rbx, %rax              /* M = ni */
    movq    %r14, %rcx              /* N = nl */
    movq    %r12, %rdx              /* K = nj */
    movq    56(%rbp), %r8           /* Y = G */
    movq    %r13, %rsi              /* X = E */
    movq    %r15, %rdi              /* Z = F */

    /* Triple loop */
    xorq    %r10, %r10              /* i = 0 */
.L3_i:
    cmpq    %rax, %r10
    jge     .L3_end_i
    /* xrow = E + i*K */
    movq    %rsi, %r11
    movq    %r10, %r9
    imulq   %rdx, %r9
    shlq    $3, %r9
    addq    %r9, %r11               /* r11 = xrow */
    /* yrow = G + i*N */
    movq    %r8, %r9
    imulq   %rcx, %r10
    shlq    $3, %r10
    addq    %r10, %r9               /* r9 = yrow */
    /* j loop */
    xorq    %r10, %r10              /* j = 0 */
.L3_j:
    cmpq    %rcx, %r10
    jge     .L3_next_i
    vxorpd  %xmm0, %xmm0, %xmm0
    /* k loop */
    xorq    %r12, %r12              /* k = 0 */
    movq    %r11, %r13              /* A_ptr = xrow */
    movq    %rdi, %r14              /* B_ptr = Z */
    movq    %rcx, %r15
    imulq   %r12, %r15              /* k*N */
    addq    %r15, %r14
    addq    %r10, %r14
    shlq    $3, %r14
    addq    %rdi, %r14
.L3_k:
    cmpq    %rdx, %r12
    jge     .L3_store
    vmovsd  (%r13), %xmm1
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r13
    movq    %rcx, %r15
    shlq    $3, %r15
    addq    %r15, %r14
    incq    %r12
    jmp     .L3_k
.L3_store:
    vmovsd  %xmm0, (%r9)
    incq    %r10
    addq    $8, %r9
    jmp     .L3_j
.L3_next_i:
    incq    %r10
    jmp     .L3_i
.L3_end_i:

    /* Epilogue */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
