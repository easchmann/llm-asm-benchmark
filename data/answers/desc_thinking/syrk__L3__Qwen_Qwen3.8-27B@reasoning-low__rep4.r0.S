    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16
    pushq   %r17

    # Save arguments: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rcx=C, rdx=A
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rcx, %r14
    movq    %rdx, %r15
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3

    # Precompute strides in bytes
    movq    %r13, %r16
    salq    $3, %r16              # r16 = m * 8
    movq    %r12, %r17
    salq    $3, %r17              # r17 = n * 8

    xorq    %rax, %rax            # i = 0
.Louter:
    cmpq    %r12, %rax
    jbe     .Lend

    # r11 = &A[i][0]
    movq    %rax, %r11
    imulq   %r16, %r11
    addq    %r15, %r11

    # rdx = &C[i][0]
    movq    %rax, %rdx
    imulq   %r17, %rdx
    addq    %r14, %rdx

    xorq    %rbx, %rbx            # j = 0
.Lmiddle:
    cmpq    %rax, %rbx
    ja      .Lmid_done

    movq    %r11, %rcx            # rcx = &A[i][0]

    # r8 = &A[j][0]
    movq    %rbx, %r8
    imulq   %r16, %r8
    addq    %r15, %r8

    # --- Dot product: dot = sum(A[i][k] * A[j][k]) for k=0..m-1 ---
    # r10 = m % 4 (scalar tail count), r9 = m / 4 (SIMD block count)
    movq    %r13, %r10
    andq    $3, %r10
    movq    %r13, %r9
    shrq    $2, %r9

    # Phase 1: scalar tail
    xorps   %xmm7, %xmm7
    testq   %r10, %r10
    jz      .Ls_done
.Lscalar:
    movsd   (%rcx), %xmm5
    mulsd   (%r8), %xmm5
    addsd   %xmm5, %xmm7
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r10
    jnz     .Lscalar
.Ls_done:

    # Phase 2: AVX2 main loop (4 doubles at a time)
    vpxor   %ymm4, %ymm4, %ymm4
    testq   %r9, %r9
    jz      .Ld_done
.Lsimd:
    vmovupd (%r8), %ymm5
    vmulpd  (%rcx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $32, %rcx
    addq    $32, %r8
    decq    %r9
    jnz     .Lsimd
.Ld_done:

    # Horizontal sum of ymm4 = [s0, s1, s2, s3]
    vhaddpd %ymm4, %ymm4, %ymm4   # [s0+s1, s2+s3, ...]
    vhaddpd %xmm4, %xmm4, %xmm4   # [s0+s1+s2+s3, ...]
    addsd   %xmm7, %xmm4          # add scalar tail

    # C[i][j] = beta * C[i][j] + alpha * dot
    movq    %rbx, %r10
    imulq   $8, %r10
    addq    %rdx, %r10            # r10 = &C[i][j]

    movsd   (%r10), %xmm6
    mulsd   %xmm3, %xmm6          # beta * C[i][j]
    mulsd   %xmm2, %xmm4          # alpha * dot
    addsd   %xmm4, %xmm6          # beta*C[i][j] + alpha*dot
    movsd   %xmm6, (%r10)

    incq    %rbx
    jmp     .Lmiddle
.Lmid_done:

    incq    %rax
    jmp     .Louter
.Lend:
    popq    %r17
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
