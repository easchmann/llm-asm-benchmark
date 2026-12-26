/* gemver: A = A + u1*v1^T + u2*v2^T; x = x + beta*A^T*y + z; w = w + alpha*A*x */

    .text
    .globl gemver
    .type gemver,@function

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $112, %rsp

    /* local slots (relative to %rbp) */
    /* n     -48
       A     -56
       u1    -64
       v1    -72
       u2    -80
       v2    -88
       w     -96
       x    -104
       y    -112
       z    -120
       alpha-128
       beta -136
       tmp  -144 */

    movq    %rdi, -48(%rbp)
    movq    %rsi, -56(%rbp)
    movq    %rdx, -64(%rbp)
    movq    %rcx, -72(%rbp)
    movq    %r8,  -80(%rbp)
    movq    %r9,  -88(%rbp)
    movq    16(%rbp), %rax      /* w */
    movq    %rax, -96(%rbp)
    movq    24(%rbp), %rax      /* x */
    movq    %rax, -104(%rbp)
    movq    32(%rbp), %rax      /* y */
    movq    %rax, -112(%rbp)
    movq    40(%rbp), %rax      /* z */
    movq    %rax, -120(%rbp)
    movsd   %xmm0, -128(%rbp)   /* alpha */
    movsd   %xmm1, -136(%rbp)   /* beta */

    /* allocate tmp[n] on stack */
    movq    -48(%rbp), %r10
    leaq    0(,%r10,8), %r11
    addq    $15, %r11
    andq    $-16, %r11
    subq    %r11, %rsp
    movq    %rsp, -144(%rbp)

    /* ===================== Phase 1: A += u1*v1^T + u2*v2^T ===================== */
    movq    -48(%rbp), %r15     /* n */
    movq    -56(%rbp), %r14     /* A */
    movq    -64(%rbp), %r13     /* u1 */
    movq    -72(%rbp), %r12     /* v1 */
    movq    -80(%rbp), %rbx     /* u2 */
    movq    -88(%rbp), %r11     /* v2 */

    xor     %rax, %rax
.Lp1_i_loop:
    cmp     %rax, %r15
    jle     .Lp1_done

    mov     %rax, %r10
    imul    %r15, %r10
    lea     (%r14,%r10,8), %r9  /* row ptr A[i*n] */

    movsd   (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movsd   (%rbx,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xor     %rcx, %rcx
.Lp1_j_vec:
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .Lp1_j_tail
    vmovupd (%r12,%rcx,8), %ymm2
    vmovupd (%r11,%rcx,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd (%r9,%rcx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rcx,8)
    add     $4, %rcx
    jmp     .Lp1_j_vec
.Lp1_j_tail:
    cmp     %rcx, %r15
    jle     .Lp1_j_done
    movsd   (%r12,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r11,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%r9,%rcx,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r9,%rcx,8)
    inc     %rcx
    jmp     .Lp1_j_tail
.Lp1_j_done:
    inc     %rax
    jmp     .Lp1_i_loop
.Lp1_done:

    /* ===================== Phase 2a: tmp[j] = sum_i A[i,j]*y[i] ===================== */
    movq    -48(%rbp), %r15     /* n */
    movq    -56(%rbp), %r14     /* A */
    movq    -112(%rbp), %r13    /* y */
    movq    -144(%rbp), %r12    /* tmp */

    xor     %rcx, %rcx
.Lzero_vec:
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .Lzero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rcx,8)
    add     $4, %rcx
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %rcx, %r15
    jle     .Lzero_done
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12,%rcx,8)
    inc     %rcx
    jmp     .Lzero_tail
.Lzero_done:

    xor     %rax, %rax
.Lp2a_i_loop:
    cmp     %rax, %r15
    jle     .Lp2a_done

    mov     %rax, %r10
    imul    %r15, %r10
    lea     (%r14,%r10,8), %r9   /* row ptr A[i*n] */

    movsd   (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor     %rcx, %rcx
.Lp2a_j_vec:
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .Lp2a_j_tail
    vmovupd (%r9,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r12,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rcx,8)
    add     $4, %rcx
    jmp     .Lp2a_j_vec
.Lp2a_j_tail:
    cmp     %rcx, %r15
    jle     .Lp2a_j_done
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r12,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r12,%rcx,8)
    inc     %rcx
    jmp     .Lp2a_j_tail
.Lp2a_j_done:
    inc     %rax
    jmp     .Lp2a_i_loop
.Lp2a_done:

    /* ===================== Phase 2b: x[j] += beta*tmp[j] + z[j] ===================== */
    movq    -48(%rbp), %r15     /* n */
    movq    -104(%rbp), %r14    /* x */
    movq    -144(%rbp), %r13    /* tmp */
    movq    -120(%rbp), %r12    /* z */
    movsd   -136(%rbp), %xmm0   /* beta */
    vbroadcastsd %xmm0, %ymm0

    xor     %rcx, %rcx
.Lp2b_vec:
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .Lp2b_tail
    vmovupd (%r13,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r12,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rcx,8)
    add     $4, %rcx
    jmp     .Lp2b_vec
.Lp2b_tail:
    cmp     %rcx, %r15
    jle     .Lp2b_done
    movsd   (%r13,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r12,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%r14,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r14,%rcx,8)
    inc     %rcx
    jmp     .Lp2b_tail
.Lp2b_done:

    /* ===================== Phase 3: w[i] += alpha * sum_j A[i,j]*x[j] ===================== */
    movq    -48(%rbp), %r15     /* n */
    movq    -56(%rbp), %r14     /* A */
    movq    -104(%rbp), %r13    /* x */
    movq    -96(%rbp), %r12     /* w */
    movsd   -128(%rbp), %xmm0   /* alpha */
    vbroadcastsd %xmm0, %ymm0

    xor     %rax, %rax
.Lp3_i_loop:
    cmp     %rax, %r15
    jle     .Lp3_done

    mov     %rax, %r10
    imul    %r15, %r10
    lea     (%r14,%r10,8), %r9   /* row ptr A[i*n] */

    vxorpd  %ymm1, %ymm1, %ymm1

    xor     %rcx, %rcx
.Lp3_j_vec:
    mov     %r15, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jl      .Lp3_j_tail
    vmovupd (%r9,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1
    add     $4, %rcx
    jmp     .Lp3_j_vec
.Lp3_j_tail:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

.Lp3_tail_loop:
    cmp     %rcx, %r15
    jle     .Lp3_tail_done
    movsd   (%r9,%rcx,8), %xmm2
    movsd   (%r13,%rcx,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    inc     %rcx
    jmp     .Lp3_tail_loop
.Lp3_tail_done:
    mulsd   %xmm0, %xmm1
    movsd   (%r12,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r12,%rax,8)

    inc     %rax
    jmp     .Lp3_i_loop
.Lp3_done:

    vzeroupper

    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
