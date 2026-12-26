.section .text
.globl syrk
.type syrk, @function

syrk:
    /* Prologue: save callee-saved registers and align stack to 16 bytes */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* Ensure 16-byte stack alignment */

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* m */
    /* xmm0 = alpha, xmm1 = beta */
    movq    %rdx, %r14          /* C */
    movq    %rcx, %r15          /* A */

    /* Compute stride_A = m * 8 (bytes per row of A) */
    movq    %r13, %r8
    shlq    $3, %r8             /* r8 = stride_A */

    /* Broadcast alpha and beta to XMM registers for vector ops (SSE2) */
    /* xmm4 = alpha_vec (both slots) */
    movapd  %xmm0, %xmm4
    shufpd  $0, %xmm4, %xmm4    /* broadcast low double */
    /* xmm5 = beta_vec */
    movapd  %xmm1, %xmm5
    shufpd  $0, %xmm5, %xmm5

    /* Outer loop over i (0 .. n-1) */
    xorq    %rbx, %rbx          /* i = 0 */
.loop_i:
    cmpq    %r12, %rbx
    jge     .end_i

    /* base_C_i = C + i * n * 8 */
    movq    %rbx, %rax
    mulq    %r12                /* rdx:rax = i * n */
    leaq    (%r14,%rax,8), %rdi /* rdi = base_C_i */

    /* base_A_i = A + i * m * 8 */
    movq    %rbx, %rax
    mulq    %r13                /* rdx:rax = i * m */
    leaq    (%r15,%rax,8), %rsi /* rsi = base_A_i */

    /* Loop over j in chunks of 2 */
    xorq    %r9, %r9            /* j = 0 */
.loop_j:
    cmpq    %rbx, %r9
    jg      .end_j              /* j > i -> done with this i */

    /* Check if at least 2 elements remain (j+1 <= i) */
    movq    %rbx, %rax
    subq    %r9, %rax           /* rax = i - j */
    cmpq    $1, %rax
    jl      .j_scalar           /* fewer than 2 left -> scalar cleanup */

    /* ---- Vector chunk (2 elements) ---- */
    /* Load C[i, j..j+1] and scale by beta */
    movupd  (%rdi,%r9,8), %xmm2
    mulpd   %xmm5, %xmm2        /* xmm2 = C_chunk * beta */

    /* Accumulator for dot products */
    xorpd   %xmm3, %xmm3        /* xmm3 = 0 */

    /* Precompute base addresses for A[j, k] and A[j+1, k] */
    movq    %r9, %rax
    mulq    %r8                 /* rax = j * stride_A */
    addq    %r15, %rax          /* rax = A + j * m * 8 */
    movq    %rax, %r10          /* base_A_j */
    leaq    (%r10,%r8), %r11    /* base_A_j1 */

    /* Inner loop over k */
    xorq    %rcx, %rcx          /* k = 0 */
.loop_k_vec:
    cmpq    %r13, %rcx
    jge     .end_k_vec

    /* Load A[i, k] and broadcast to both slots of xmm6 */
    movsd   (%rsi,%rcx,8), %xmm6
    shufpd  $0, %xmm6, %xmm6    /* xmm6 = [A_ik, A_ik] */

    /* Load A[j, k] and A[j+1, k] */
    movsd   (%r10,%rcx,8), %xmm7    /* A_jk */
    movsd   (%r11,%rcx,8), %xmm8    /* A_j1k */
    /* Combine into xmm9 = [A_jk, A_j1k] */
    movapd  %xmm7, %xmm9
    unpcklpd %xmm8, %xmm9

    /* Multiply: xmm9 *= xmm6 (A_ik * A_jk) */
    mulpd   %xmm6, %xmm9
    /* Multiply by alpha */
    mulpd   %xmm4, %xmm9
    /* Accumulate */
    addpd   %xmm9, %xmm3

    incq    %rcx
    jmp     .loop_k_vec
.end_k_vec:

    /* Add accumulated to C chunk and store */
    addpd   %xmm3, %xmm2
    movupd  %xmm2, (%rdi,%r9,8)

    addq    $2, %r9
    jmp     .loop_j

/* ---- Scalar cleanup for remaining 1 element ---- */
.j_scalar:
    /* r9 holds current j (== i) */
    /* Load C[i, j] and scale by beta */
    movsd   (%rdi,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2        /* xmm2 *= beta (scalar beta in xmm1) */

    /* Accumulator */
    xorpd   %xmm3, %xmm3

    /* Base address for A[j, k] */
    movq    %r9, %rax
    mulq    %r8
    addq    %r15, %rax
    movq    %rax, %r10          /* base_A_j */

    /* Inner loop over k */
    xorq    %rcx, %rcx
.loop_k_scalar:
    cmpq    %r13, %rcx
    jge     .end_k_scalar

    movsd   (%rsi,%rcx,8), %xmm6    /* A_ik */
    movsd   (%r10,%rcx,8), %xmm7    /* A_jk */
    mulsd   %xmm7, %xmm6            /* A_ik * A_jk */
    mulsd   %xmm0, %xmm6            /* * alpha (scalar alpha in xmm0) */
    addsd   %xmm6, %xmm3

    incq    %rcx
    jmp     .loop_k_scalar
.end_k_scalar:

    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdi,%r9,8)

    incq    %r9
    jmp     .loop_j

.end_j:
    incq    %rbx
    jmp     .loop_i

.end_i:
    /* Epilogue: restore registers and stack */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
