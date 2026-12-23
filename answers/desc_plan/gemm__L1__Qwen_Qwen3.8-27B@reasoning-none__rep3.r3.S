.text
.globl gemm
.type gemm, @function

gemm:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11

    /* 
       System V AMD64 ABI:
       RDI = ni
       RSI = nj
       RDX = nk
       XMM0 = alpha
       XMM1 = beta
       R9  = C
       [RSP+0] = A (after pushes, originally [rsp+8])
       [RSP+8] = B (after pushes, originally [rsp+16])
       
       Let's map carefully:
       Original RSP at entry:
       [RSP+0] : return address
       [RSP+8] : A
       [RSP+16]: B
       
       We pushed:
       rbp, rbx, r12, r13, r14, r15, r10, r11
       That's 8 registers = 64 bytes.
       
       So RBP = RSP_entry
       Current RSP = RSP_entry - 64
       
       A is at RBP + 8
       B is at RBP + 16
    */
    
    mov    8(%rbp), %r10    /* A ptr */
    mov    16(%rbp), %r11   /* B ptr */
    
    /* Precompute strides in bytes */
    /* r13 = nj * 8 (stride for C and B rows) */
    mov    %rsi, %r13
    imul   $8, %r13

    /* Save alpha and beta to XMM6 and XMM7 for scalar use, and YMM6/YMM7 for vector use */
    /* XMM0 = alpha, XMM1 = beta */
    vmovapd %xmm0, %xmm6    /* xmm6 = alpha (scalar) */
    vmovapd %xmm1, %xmm7    /* xmm7 = beta (scalar) */
    
    vbroadcastsd %xmm6, %ymm6  /* ymm6 = alpha broadcast */
    vbroadcastsd %xmm7, %ymm7  /* ymm7 = beta broadcast */

    xor    %ebx, %ebx          /* i = 0 */

.Li_loop:
    cmp    %rdi, %rbx          /* i < ni */
    jge    .Lend

    /* C_i base = R9 + RBX * (nj * 8) */
    mov    %rbx, %rax
    mul    %r13
    add    %r9, %rax
    mov    %rax, %r14          /* r14 = C_i base */

    /* Phase 1: C[i] *= beta */
    xor    %r15d, %r15d        /* vec_j_count = 0 */

.Lvec_beta:
    mov    %r15, %rcx
    shl    $2, %rcx            /* j = vec_count * 4 */
    cmp    %rsi, %rcx
    jge    .Ltail_beta

    vmovapd (%r14, %rcx, 8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovapd %ymm0, (%r14, %rcx, 8)

    inc    %r15
    jmp    .Lvec_beta

.Ltail_beta:
    mov    %r15, %rcx
    shl    $2, %rcx

.Lscalar_beta:
    cmp    %rsi, %rcx
    jge    .Lphase1_done

    movsd  (%r14, %rcx, 8), %xmm0
    mulsd  %xmm7, %xmm0
    movsd  %xmm0, (%r14, %rcx, 8)

    inc    %rcx
    jmp    .Lscalar_beta

.Lphase1_done:
    xor    %r12d, %r12d        /* k = 0 */

.Lk_loop:
    cmp    %rdx, %r12          /* k < nk */
    jge    .Lnext_i

    /* Load A[i][k] */
    /* Address = R10 + (RBX * RDX + R12) * 8 */
    mov    %rbx, %rcx
    mul    %rdx
    add    %r12, %rcx
    imul   $8, %rcx
    add    %r10, %rcx

    movsd  (%rcx), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* ymm1 = A[i][k] * alpha */
    vmulpd  %ymm6, %ymm1, %ymm1

    /* Extract scalar factor for tail: xmm2 = alpha * A[i][k] */
    vextractf128 $0, %ymm1, %xmm2

    /* B_k base = R11 + R12 * (nj * 8) */
    mov    %r12, %rcx
    mul    %r13
    add    %r11, %rcx
    mov    %rcx, %r15          /* r15 = B_k base */

    xor    %eax, %eax          /* vec_j_count = 0 */

.Lvec_accum:
    mov    %rax, %rcx
    shl    $2, %rcx
    cmp    %rsi, %rcx
    jge    .Ltail_accum

    vmovapd (%r14, %rcx, 8), %ymm0   /* C[i][j..j+3] */
    vmovapd (%r15, %rcx, 8), %ymm3   /* B[k][j..j+3] */

    /* ymm3 = B * (alpha * A) */
    vmulpd  %ymm1, %ymm3, %ymm3

    /* ymm0 = C + ... */
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovapd %ymm0, (%r14, %rcx, 8)

    inc    %rax
    jmp    .Lvec_accum

.Ltail_accum:
    mov    %rax, %rcx
    shl    $2, %rcx

.Lscalar_accum:
    cmp    %rsi, %rcx
    jge    .Lk_done

    movsd  (%r14, %rcx, 8), %xmm0   /* C */
    movsd  (%r15, %rcx, 8), %xmm3   /* B */

    /* xmm3 = B * (alpha * A) */
    mulsd  %xmm2, %xmm3

    /* xmm0 += xmm3 */
    addsd  %xmm3, %xmm0

    movsd  %xmm0, (%r14, %rcx, 8)

    inc    %rcx
    jmp    .Lscalar_accum

.Lk_done:
    inc    %r12
    jmp    .Lk_loop

.Lnext_i:
    inc    %rbx
    jmp    .Li_loop

.Lend:
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size gemm, .-gemm
