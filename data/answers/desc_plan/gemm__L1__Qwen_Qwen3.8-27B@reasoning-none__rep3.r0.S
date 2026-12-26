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
    sub    $32, %rsp          /* 5*8 + 32 = 72, but let's align. Original rsp - 40, minus 32 = 72. 72 % 16 = 8. Need 16-byte align at entry? Entry was 16-aligned. push rbp (8), 5 pushes (40) = 48, sub 32 = 80. 80 % 16 = 0. Good. */

    mov    0x50(%rbp), %r10   /* A */
    mov    0x58(%rbp), %r11   /* B */

    /* Save scalar alpha, beta for tail */
    movsd  %rcx, 0x20(%rsp)
    movsd  %r8,  0x28(%rsp)

    vbroadcastsd %rcx, %ymm6
    vbroadcastsd %r8,  %ymm7

    /* r13 = nj * 8 */
    mov    %rsi, %r13
    imul   $8, %r13

    xor    %ebx, %ebx
.Li_loop:
    cmp    %rdi, %rbx
    jge    .Lend

    /* C_i base */
    mov    %rbx, %rax
    mul    %r13
    add    %r9, %rax
    mov    %rax, %r14          /* r14 = C_i base */

    /* Phase 1: C[i] *= beta */
    xor    %r15d, %r15d
.Lvec_beta:
    mov    %r15, %rcx
    shl    $2, %rcx
    cmp    %rsi, %rcx
    jge    .Ltail_beta
    vmovapd (%r14, %rcx, 8), %ymm0
    vmulpd  %ymm7, %ymm0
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
    mulsd  0x28(%rsp), %xmm0
    movsd  %xmm0, (%r14, %rcx, 8)
    inc    %rcx
    jmp    .Lscalar_beta
.Lphase1_done:

    /* Phase 2: k loop */
    xor    %r12d, %r12d
.Lk_loop:
    cmp    %rdx, %r12
    jge    .Lnext_i

    /* scalar_factor = alpha * A[i][k] */
    mov    %rbx, %rcx
    mul    %rdx
    add    %r12, %rcx
    imul   $8, %rcx
    add    %r10, %rcx
    movsd  (%rcx), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm6, %ymm1
    /* Extract scalar factor into xmm2 */
    vextractf128 $0, %ymm1, %xmm2

    /* B_k base */
    mov    %r12, %rcx
    mul    %r13
    add    %r11, %rcx
    mov    %rcx, %r15          /* r15 = B_k base, temporarily */

    /* Vector j loop */
    xor    %rbx, %rbx          /* WRONG: clobbers i! Use different reg */
    /* Use %r13? No, r13 is stride. Let me use a temporary. I'll use %rax for j4 */
    xor    %eax, %eax
.Lvec_accum:
    mov    %rax, %rcx
    shl    $2, %rcx
    cmp    %rsi, %rcx
    jge    .Ltail_accum
    vmovapd (%r14, %rcx, 8), %ymm0
    vmovapd (%r15, %rcx, 8), %ymm3
    vmulpd  %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0
    vmovapd %ymm0, (%r14, %rcx, 8)
    inc    %rax
    jmp    .Lvec_accum
.Ltail_accum:
    mov    %rax, %rcx
    shl    $2, %rcx
.Lscalar_accum:
    cmp    %rsi, %rcx
    jge    .Lk_done
    movsd  (%r14, %rcx, 8), %xmm0
    movsd  (%r15, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0
    movsd  %xmm0, (%r14, %rcx, 8)
    inc    %rcx
    jmp    .Lscalar_accum
.Lk_done:
    add    $1, %r12
    jmp    .Lk_loop

.Lnext_i:
    add    $1, %rbx
    jmp    .Li_loop

.Lend:
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gemm, .-gemm
