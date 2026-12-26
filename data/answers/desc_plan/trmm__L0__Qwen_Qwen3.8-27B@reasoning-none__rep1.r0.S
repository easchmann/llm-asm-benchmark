    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %r12         # m
    movq    %rsi, %r15         # n
    movq    %rdx, %r13         # A
    movq    %rcx, %r14         # B
    vbroadcastsd  %ymm0, %xmm0

    # m*8 stride for A
    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %r11         # r11 = m8

    xorl    %ebx, %ebx         # i = 0

.LL_outer:
    cmpq    %r12, %rbx
    jge     .LL_exit

    # i = rbx
    # B row i: B + i*n*8
    movq    %rbx, %rax
    movq    %r15, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r14, %rcx), %r10   # r10 = &B[i][0]

    # Number of 4-col vectors
    movq    %r15, %rax
    shrq    $2, %rax
    movq    %rax, %r8            # r8 = n/4

    xorl    %ecx, %ecx           # jvec = 0

.LL_jvec:
    cmpq    %r8, %rcx
    jge     .LL_jvec_end

    # &B[i][jvec*4]
    movq    %rcx, %r9
    salq    $5, %r9              # *32
    leaq    (%r10, %r9), %r9     # r9 = &B[i][jvec*4]

    vmovupd %ymm4, (%r9)
    vpxor   %ymm1, %ymm1

    # k from i+1 to m-1
    movq    %rbx, %rax
    addq    $1, %rax
    cmpq    %r12, %rax
    jge     .LL_scale

    # ptr_A = A + ((i+1)*m + i)*8
    movq    %rbx, %rax
    addq    $1, %rax
    movq    %r12, %rcx
    imulq   %rax, %rcx
    addq    %rbx, %rcx
    salq    $3, %rcx
    leaq    (%r13, %rcx), %rdx   # rdx = ptr_A

    # ptr_B = B + (i+1)*n*8 + jvec*32
    movq    %rbx, %rax
    addq    $1, %rax
    movq    %r15, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r14, %rcx), %r10   # r10 = B + (i+1)*n*8
    # Add jvec*32 (already computed in r9 before, but r9 was overwritten? No, r9 is still &B[i][jvec*4])
    # jvec*32 = r9 - r10_original where r10_original = &B[i][0]
    # Actually, &B[i][jvec*4] - &B[i][0] = jvec*32
    # So ptr_B = (B + (i+1)*n*8) + (jvec*32) = current_r10 + (r9 - original_r10)
    # But I overwrote r10. Let me save jvec*32 first.

    # Ugh. Let me just recompute:
    # jvec*32
    movq    %rcx, %rax           # rax = jvec
    salq    $5, %rax
    leaq    (%r10, %rax), %r10   # r10 = ptr_B

    # k counter
    movq    %rbx, %r11
    addq    $1, %r11

.LL_kloop:
    cmpq    %r12, %r11
    jge     .LL_kdone

    vmovsd  %xmm2, (%rdx)
    vbroadcastsd %ymm2, %xmm2
    vmovupd %ymm3, (%r10)
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1

    leaq    (%rdx, %r11), %rax   # WRONG, r11 is k, not m8!
    # Need m8 stride. r11 was m8 but I reused it.
    # Let me use a different reg for k.

    # I'll use %r14? No, r14 is B base (callee saved, ok to use temporarily since we saved it).
    # Actually r14 is saved on stack, so I can use it freely.
    movq    %r12, %rax
    salq    $3, %rax
    leaq    (%rdx, %rax), %rdx

    movq    %r15, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %r10

    addq    $1, %r11
    jmp     .LL_kloop

.LL_kdone:
    vaddpd  %ymm4, %ymm1, %ymm1

.LL_scale:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)

    addq    $1, %rcx
    jmp     .LL_jvec

.LL_jvec_end:
    # Remainder: n % 4
    movq    %r15, %rax
    andq    $3, %rax
    jz      .LL_next_i

    # Position of remainder in B row i: (n/4)*4 elements
    movq    %r15, %rcx
    shrq    $2, %rcx
    salq    $5, %rcx             # *32
    leaq    (%r10, %rcx), %r10   # Wait, r10 is ptr_B from last kloop iteration, wrong!
    # Need &B[i][(n/4)*4]
    # &B[i][0] was original r10... I lost it.

    # Recompute: B + i*n*8 + (n/4)*4*8
    movq    %rbx, %rax
    movq    %r15, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r14, %rcx), %r10
    # Add (n/4)*32
    movq    %r15, %rax
    shrq    $2, %rax
    salq    $5, %rax
    leaq    (%r10, %rax), %r10

    # Process scalar elements
    xorl    %ecx, %ecx
    movq    %r15, %rax
    andq    $3, %rax
    movq    %rax, %r8            # r8 = rem

.LL_scalar_loop:
    cmpq    $0, %r8
    jle     .LL_next_i

    # Load B[i][j]
    vmovsd  %xmm4, (%r10)
    vpxor   %xmm1, %xmm1

    # k loop
    movq    %rbx, %rax
    addq    $1, %rax
    cmpq    %r12, %rax
    jge     .LL_scalar_scale

    movq    %rbx, %rax
    addq    $1, %rax
    movq    %r12, %rcx
    imulq   %rax, %rcx
    addq    %rbx, %rcx
    salq    $3, %rcx
    leaq    (%r13, %rcx), %rdx

    # ptr_B for scalar: B + (i+1)*n*8 + j*8
    # j*8 = r10 - B_row_i_base
    # B_row_i_base = B + i*n*8
    # I have r10 = &B[i][j] so j*8 = r10 - (B + i*n*8)
    # B + (i+1)*n*8 + j*8 = (B + i*n*8) + n*8 + j*8 = r10 + n*8
    movq    %r15, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %r10   # r10 = &B[i+1][j]

    movq    %rbx, %r11
    addq    $1, %r11

.LL_skloop:
    cmpq    %r12, %r11
    jge     .LL_skdone

    vmovsd  %xmm2, (%rdx)
    vmulsd  %xmm2, (%r10), %xmm2  # A[k,i] * B[k,j] -- wait, need to multiply xmm2 by [r10]
    # Actually: xmm2 = A[k,i], load B[k,j] and multiply
    vmovsd  %xmm3, (%r10)
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm1

    movq    %r12, %rax
    salq    $3, %rax
    leaq    (%rdx, %rax), %rdx

    movq    %r15, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %r10

    addq    $1, %r11
    jmp     .LL_skloop

.LL_skdone:
    vaddsd  %xmm4, %xmm1, %xmm1

.LL_scalar_scale:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)

    addq    $8, %r10
    decq    %r8
    jmp     .LL_scalar_loop

.LL_next_i:
    addq    $1, %rbx
    jmp     .LL_outer

.LL_exit:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
