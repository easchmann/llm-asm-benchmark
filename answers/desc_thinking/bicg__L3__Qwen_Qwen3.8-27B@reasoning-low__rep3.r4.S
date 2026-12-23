    .globl bicg
    .type  bicg, @function

bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
    # 7th arg (r) is on stack at [rsp+56] after 6 pushes
    movq    56(%rsp), %r15
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14

    # --- Zero s[0..m-1] ---
    vpxorq  %ymm0, %ymm0, %ymm0
    movq    %rcx, %rbp
    movq    %r12, %rbx
    shrq    $2, %rbx
.Lzero_main:
    testq   %rbx, %rbx
    jz      .Lzero_tail
    vmovupd %ymm0, (%rbp)
    addq    $32, %rbp
    decq    %rbx
    jmp     .Lzero_main
.Lzero_tail:
    movq    %r12, %rbx
    andq    $3, %rbx
.Lzero_scalar:
    testq   %rbx, %rbx
    jz      .Lzero_done
    vmovsd  %xmm0, (%rbp)
    addq    $8, %rbp
    decq    %rbx
    jmp     .Lzero_scalar
.Lzero_done:

    # --- Main row loop: i = 0..n-1 ---
    xorl    %ebx, %ebx
.Lrow_loop:
    cmpl    %r13d, %ebx
    jge     .Lfinish

    # rbp = &A[i*m]
    movq    %r12, %rax
    shlq    $3, %rax
    imulq   %rbx, %rax
    leaq    (%r14, %rax), %rbp

    # ymm0 = broadcast r[i] to all 4 lanes (AVX1 only)
    vmovsd      (%r15, %rbx, 8), %xmm0
    vmovddup    %xmm0, %xmm0
    vmovdqa     %xmm0, %ymm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # ymm1 = 0 (YMM accumulator for q[i])
    # xmm5 = 0 (XMM accumulator for q[i] tail)
    vpxorq  %ymm1, %ymm1, %ymm1
    vpxorq  %xmm5, %xmm5, %xmm5

    # Column main loop: j = 0, 4, 8, ... < (m & ~3)
    xorl    %r11d, %r11d
    movq    %r12, %r10
    andq    $-4, %r10

.Lcol_main:
    cmpq    %r10, %r11
    jge     .Lcol_tail

    # Load A row chunk and p chunk
    vmovupd (%rbp, %r11, 8), %ymm2
    vmovupd (%r9, %r11, 8), %ymm3

    # q_acc += A_chunk * p_chunk
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    # s[j..j+3] += A_chunk * r[i]
    vmovupd (%rcx, %r11, 8), %ymm4
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx, %r11, 8)

    addq    $4, %r11
    jmp     .Lcol_main

.Lcol_tail:
    # Handle m%4 remaining scalar elements
    movq    %r12, %r10
    subq    %r11, %r10
    testq   %r10, %r10
    jz      .Lcol_done

.Lcol_scalar:
    vmovsd  (%rbp, %r11, 8), %xmm2
    vmovsd  (%r9, %r11, 8), %xmm3
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5

    vmovsd  (%rcx, %r11, 8), %xmm4
    vmulpd  %xmm0, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx, %r11, 8)

    incq    %r11
    decq    %r10
    testq   %r10, %r10
    jnz     .Lcol_scalar
.Lcol_done:

    # Merge scalar XMM accumulator into YMM accumulator
    vextractf128 $0, %ymm1, %xmm6
    vaddpd       %xmm5, %xmm6, %xmm6
    vinsertf128  $0, %xmm6, %ymm1, %ymm1

    # Horizontal sum of ymm1 -> q[i]
    vextractf128 $1, %ymm1, %xmm4
    vaddpd   %xmm4, %xmm1, %xmm1
    vshufpd  $0x31, %xmm1, %xmm1, %xmm4
    vaddpd   %xmm4, %xmm1, %xmm1
    vshufpd  $0x41, %xmm1, %xmm1, %xmm4
    vaddpd   %xmm4, %xmm1, %xmm1
    vmovsd   %xmm1, (%r8, %rbx, 8)

    incl    %ebx
    jmp     .Lrow_loop

.Lfinish:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg
