.section .text
.globl mm3
.type mm3, @function

mm3:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate stack slots for 6 pointers (A, B, F, C, D, G) */
    subq    $48, %rsp

    /* Save register arguments into callee-saved registers */
    movq    %rdi, %r12        /* ni  */
    movq    %rsi, %r13        /* nj  */
    movq    %rdx, %r14        /* nk  */
    movq    %rcx, %r15        /* nl  */
    movq    %r8,  %rbx        /* nm  */
    movq    %r9,  %rbp        /* E   */

    /* Load stack arguments (at original_rsp+8 ...) into temporaries */
    /* After 6 pushes, rsp = original_rsp - 48. After sub $48, rsp = original_rsp - 96.
       Stack args: A at original_rsp+8 = rsp+104, B at rsp+112, F at rsp+120,
       C at rsp+128, D at rsp+136, G at rsp+144. */
    movq    104(%rsp), %r10   /* A */
    movq    112(%rsp), %r11   /* B */
    movq    120(%rsp), %r8    /* F */
    movq    128(%rsp), %r9    /* C */
    movq    136(%rsp), %rdi   /* D */
    movq    144(%rsp), %rsi   /* G */

    /* Store pointers in our local stack slots */
    movq    %r10, 0(%rsp)     /* A */
    movq    %r11, 8(%rsp)     /* B */
    movq    %r8,  16(%rsp)    /* F */
    movq    %r9,  24(%rsp)    /* C */
    movq    %rdi, 32(%rsp)    /* D */
    movq    %rsi, 40(%rsp)    /* G */

    /* ============================================================
     * 1) E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
     * ============================================================*/
    /* Load pointers for this matmul */
    movq    0(%rsp), %r10     /* A */
    movq    8(%rsp), %r11     /* B */
    /* E is in %rbp */

    /* Strides */
    movq    %r14, %rcx
    shlq    $3, %rcx          /* stride_A = nk*8 */
    movq    %r13, %rdx
    shlq    $3, %rdx          /* stride_B = stride_E = nj*8 */

    /* Row pointers */
    movq    %rbp, %rsi        /* row_E = E */
    movq    %r10, %rdi        /* row_A = A */
    xorq    %rax, %rax        /* i = 0 */

matmul1_i_loop:
    cmpq    %r12, %rax
    jge     matmul1_done

    /* Zero row_E (length nj) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %r8
    subq    $4, %r8
    jl      matmul1_zero_scalar
    xorq    %r9, %r9          /* j = 0 */
matmul1_zero_vec:
    vmovupd %ymm0, (%rsi,%r9,8)
    addq    $4, %r9
    cmpq    %r8, %r9
    jle     matmul1_zero_vec
    cmpq    %r13, %r9
    jge     matmul1_zero_done
matmul1_zero_scalar:
    movq    $0, (%rsi,%r9,8)
    incq    %r9
    cmpq    %r13, %r9
    jl      matmul1_zero_scalar
matmul1_zero_done:

    /* k loop */
    xorq    %r8, %r8          /* k = 0 */
    movq    %r11, %r9         /* row_B = B */
matmul1_k_loop:
    cmpq    %r14, %r8
    jge     matmul1_k_done

    /* Load A[i,k] and broadcast */
    vmovsd  (%rdi,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vectorized j loop */
    xorq    %r10, %r10        /* j = 0 */
    movq    %r13, %r11
    subq    $4, %r11
matmul1_j_vec:
    cmpq    %r11, %r10
    jg      matmul1_j_scalar
    vmovupd (%r9,%r10,8), %ymm1
    vmovupd (%rsi,%r10,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r10,8)
    addq    $4, %r10
    jmp     matmul1_j_vec

matmul1_j_scalar:
    cmpq    %r13, %r10
    jge     matmul1_j_done
    vmovsd  (%r9,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)
    incq    %r10
    jmp     matmul1_j_scalar

matmul1_j_done:
    incq    %r8
    addq    %rdx, %r9         /* row_B += stride_B */
    jmp     matmul1_k_loop

matmul1_k_done:
    incq    %rax
    addq    %rdx, %rsi        /* row_E += stride_E */
    addq    %rcx, %rdi        /* row_A += stride_A */
    jmp     matmul1_i_loop

matmul1_done:

    /* ============================================================
     * 2) F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
     * ============================================================*/
    /* Load pointers */
    movq    24(%rsp), %r10    /* C */
    movq    32(%rsp), %r11    /* D */
    movq    16(%rsp), %r8     /* F */

    /* Strides */
    movq    %rbx, %rcx
    shlq    $3, %rcx          /* stride_C = nm*8 */
    movq    %r15, %rdx
    shlq    $3, %rdx          /* stride_D = stride_F = nl*8 */

    /* Row pointers */
    movq    %r8,  %rsi        /* row_F = F */
    movq    %r10, %rdi        /* row_C = C */
    xorq    %rax, %rax        /* i = 0 */

matmul2_i_loop:
    cmpq    %r13, %rax
    jge     matmul2_done

    /* Zero row_F (length nl) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %r9
    subq    $4, %r9
    jl      matmul2_zero_scalar
    xorq    %r10, %r10        /* j = 0 */
matmul2_zero_vec:
    vmovupd %ymm0, (%rsi,%r10,8)
    addq    $4, %r10
    cmpq    %r9, %r10
    jle     matmul2_zero_vec
    cmpq    %r15, %r10
    jge     matmul2_zero_done
matmul2_zero_scalar:
    movq    $0, (%rsi,%r10,8)
    incq    %r10
    cmpq    %r15, %r10
    jl      matmul2_zero_scalar
matmul2_zero_done:

    /* k loop */
    xorq    %r10, %r10        /* k = 0 */
    movq    %r11, %r9         /* row_D = D */
matmul2_k_loop:
    cmpq    %rbx, %r10
    jge     matmul2_k_done

    /* Load C[i,k] and broadcast */
    vmovsd  (%rdi,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vectorized j loop */
    xorq    %r11, %r11        /* j = 0 */
    movq    %r15, %r14
    subq    $4, %r14
matmul2_j_vec:
    cmpq    %r14, %r11
    jg      matmul2_j_scalar
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%rsi,%r11,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r11,8)
    addq    $4, %r11
    jmp     matmul2_j_vec

matmul2_j_scalar:
    cmpq    %r15, %r11
    jge     matmul2_j_done
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r11,8)
    incq    %r11
    jmp     matmul2_j_scalar

matmul2_j_done:
    incq    %r10
    addq    %rdx, %r9         /* row_D += stride_D */
    jmp     matmul2_k_loop

matmul2_k_done:
    incq    %rax
    addq    %rdx, %rsi        /* row_F += stride_F */
    addq    %rcx, %rdi        /* row_C += stride_C */
    jmp     matmul2_i_loop

matmul2_done:

    /* ============================================================
     * 3) G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
     * ============================================================*/
    /* Load pointers */
    /* E is in %rbp */
    movq    16(%rsp), %r10    /* F */
    movq    40(%rsp), %r8     /* G */

    /* Strides */
    movq    %r13, %rcx
    shlq    $3, %rcx          /* stride_E = nj*8 */
    movq    %r15, %rdx
    shlq    $3, %rdx          /* stride_F = stride_G = nl*8 */

    /* Row pointers */
    movq    %rbp, %rdi        /* row_E = E */
    movq    %r8,  %rsi        /* row_G = G */
    xorq    %rax, %rax        /* i = 0 */

matmul3_i_loop:
    cmpq    %r12, %rax
    jge     matmul3_done

    /* Zero row_G (length nl) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %r9
    subq    $4, %r9
    jl      matmul3_zero_scalar
    xorq    %r11, %r11        /* j = 0 */
matmul3_zero_vec:
    vmovupd %ymm0, (%rsi,%r11,8)
    addq    $4, %r11
    cmpq    %r9, %r11
    jle     matmul3_zero_vec
    cmpq    %r15, %r11
    jge     matmul3_zero_done
matmul3_zero_scalar:
    movq    $0, (%rsi,%r11,8)
    incq    %r11
    cmpq    %r15, %r11
    jl      matmul3_zero_scalar
matmul3_zero_done:

    /* k loop */
    xorq    %r11, %r11        /* k = 0 */
    movq    %r10, %r9         /* row_F = F */
matmul3_k_loop:
    cmpq    %r13, %r11
    jge     matmul3_k_done

    /* Load E[i,k] and broadcast */
    vmovsd  (%rdi,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Vectorized j loop */
    xorq    %r10, %r10        /* j = 0 */
    movq    %r15, %r14
    subq    $4, %r14
matmul3_j_vec:
    cmpq    %r14, %r10
    jg      matmul3_j_scalar
    vmovupd (%r9,%r10,8), %ymm1
    vmovupd (%rsi,%r10,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r10,8)
    addq    $4, %r10
    jmp     matmul3_j_vec

matmul3_j_scalar:
    cmpq    %r15, %r10
    jge     matmul3_j_done
    vmovsd  (%r9,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)
    incq    %r10
    jmp     matmul3_j_scalar

matmul3_j_done:
    incq    %r11
    addq    %rdx, %r9         /* row_F += stride_F */
    jmp     matmul3_k_loop

matmul3_k_done:
    incq    %rax
    addq    %rcx, %rdi        /* row_E += stride_E */
    addq    %rdx, %rsi        /* row_G += stride_G */
    jmp     matmul3_i_loop

matmul3_done:

    /* Epilogue */
    addq    $48, %rsp         /* deallocate pointer slots */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
