.section .text
.globl mm3
.type mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * Computes G = (A*B)*(C*D) using E and F as scratch space.
 * All matrices are row-major.
 */

.macro matmul
    /* Registers on entry:
     *   r8  = M (rows of A and output)
     *   r9  = N (cols of B and output)
     *   r10 = K (inner dimension)
     *   r11 = A (base pointer)
     *   rax = B (base pointer)
     *   rcx = Out (base pointer)
     *
     * Temporaries used (clobbered):
     *   rsi = i, rdi = j, rdx = k
     *   rbx = base_A, r12 = iN8, r13 = vec_limit / B_ptr,
     *   r14 = B_stride, r15 = base_Out
     *   ymm0 accumulator, ymm1/ymm2/ymm3 temporaries
     */

    /* Precompute B_stride = N * 8 */
    mov     r14, r9
    shl     r14, 3

    xor     rsi, rsi                /* i = 0 */
.L_loop_i_\@:
    cmp     rsi, r8
    jge     .L_end_i_\@

    /* base_A = A + i*K*8 */
    mov     rbx, rsi
    imul    rbx, r10                /* rbx = i*K */
    shl     rbx, 3                  /* rbx = i*K*8 */
    add     rbx, r11                /* rbx = base_A */

    /* iN8 = i*N*8 */
    mov     r12, rsi
    imul    r12, r9                 /* r12 = i*N */
    shl     r12, 3                  /* r12 = i*N*8 */

    xor     rdi, rdi                /* j = 0 */
.L_loop_j_vec_\@:
    /* Vector limit = N & ~3 */
    mov     r13, r9
    and     r13, -4
    cmp     rdi, r13
    jge     .L_end_j_vec_\@

    /* B_ptr = B + j*8 */
    lea     r13, [rax + rdi*8]
    /* base_Out = Out + iN8 + j*8 */
    lea     r15, [rcx + r12 + rdi*8]

    vxorpd  ymm0, ymm0, ymm0        /* zero accumulator */

    xor     rdx, rdx                /* k = 0 */
.L_loop_k_\@:
    cmp     rdx, r10
    jge     .L_end_k_\@

    vmovsd      xmm1, [rbx + rdx*8]
    vbroadcastsd ymm1, xmm1
    vmovupd     ymm2, [r13]
    vmulpd      ymm3, ymm1, ymm2
    vaddpd      ymm0, ymm0, ymm3
    add         r13, r14
    inc         rdx
    jmp         .L_loop_k_\@
.L_end_k_\@:

    vmovupd [r15], ymm0

    add     rdi, 4
    jmp     .L_loop_j_vec_\@
.L_end_j_vec_\@:

    /* Scalar remainder for j */
.L_loop_j_scalar_\@:
    cmp     rdi, r9
    jge     .L_end_j_scalar_\@

    lea     r13, [rax + rdi*8]          /* B_ptr_scalar */
    lea     r15, [rcx + r12 + rdi*8]    /* Out_ptr_scalar */

    vxorpd  xmm0, xmm0, xmm0
    xor     rdx, rdx
.L_loop_k_scalar_\@:
    cmp     rdx, r10
    jge     .L_end_k_scalar_\@

    vmovsd  xmm1, [rbx + rdx*8]
    vmovsd  xmm2, [r13]
    vmulsd  xmm3, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm3
    add     r13, r14
    inc     rdx
    jmp     .L_loop_k_scalar_\@
.L_end_k_scalar_\@:

    vmovsd  [r15], xmm0

    inc     rdi
    jmp     .L_loop_j_scalar_\@
.L_end_j_scalar_\@:

    inc     rsi
    jmp     .L_loop_i_\@
.L_end_i_\@:
.endm

mm3:
    /* Prologue: save callee-saved registers and set up stack frame */
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 128                /* space for 7 pointers + 5 sizes (96 bytes) + padding */

    /* Save all arguments to stack slots for easy access */
    /* Register arguments: RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E */
    mov     [rsp+0],   r9           /* E  */
    mov     [rsp+8],   [rbp+16]     /* A  */
    mov     [rsp+16],  [rbp+24]     /* B  */
    mov     [rsp+24],  [rbp+32]     /* F  */
    mov     [rsp+32],  [rbp+40]     /* C  */
    mov     [rsp+40],  [rbp+48]     /* D  */
    mov     [rsp+48],  [rbp+56]     /* G  */
    mov     [rsp+56],  rdi          /* ni */
    mov     [rsp+64],  rsi          /* nj */
    mov     [rsp+72],  rdx          /* nk */
    mov     [rsp+80],  rcx          /* nl */
    mov     [rsp+88],  r8           /* nm */

    /* ---------- Kernel 1: E = A * B (ni x nk) * (nk x nj) ---------- */
    mov     r8,  [rsp+56]           /* M = ni */
    mov     r9,  [rsp+64]           /* N = nj */
    mov     r10, [rsp+72]           /* K = nk */
    mov     r11, [rsp+8]            /* A = A */
    mov     rax, [rsp+16]           /* B = B */
    mov     rcx, [rsp+0]            /* Out = E */
    matmul

    /* ---------- Kernel 2: F = C * D (nj x nm) * (nm x nl) ---------- */
    mov     r8,  [rsp+64]           /* M = nj */
    mov     r9,  [rsp+80]           /* N = nl */
    mov     r10, [rsp+88]           /* K = nm */
    mov     r11, [rsp+32]           /* A = C */
    mov     rax, [rsp+40]           /* B = D */
    mov     rcx, [rsp+24]           /* Out = F */
    matmul

    /* ---------- Kernel 3: G = E * F (ni x nj) * (nj x nl) ---------- */
    mov     r8,  [rsp+56]           /* M = ni */
    mov     r9,  [rsp+80]           /* N = nl */
    mov     r10, [rsp+64]           /* K = nj */
    mov     r11, [rsp+0]            /* A = E */
    mov     rax, [rsp+24]           /* B = F */
    mov     rcx, [rsp+48]           /* Out = G */
    matmul

    /* Epilogue */
    add     rsp, 128
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

.size mm3, .-mm3
