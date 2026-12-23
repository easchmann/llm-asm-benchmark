# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V x86-64 calling convention:
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack layout:
    # [rsp]       : saved rbx (pushed)
    # [rsp+8]     : saved rbp
    # [rsp+16]    : saved r12
    # [rsp+24]    : saved r13
    # [rsp+32]    : saved r14
    # [rsp+40]    : saved r15
    # [rsp+48]    : local area starts
    #   [rsp+48]  to [rsp+48+255] : saved ymm0..ymm7 (256 bytes)
    #   [rsp+304] to [rsp+304+31] : temp for gather addresses (32 bytes)
    # Total local: 288 bytes
    subq    $288, %rsp

    # Save YMM registers
    vmovdqa %ymm0, 48(%rsp)
    vmovdqa %ymm1, 80(%rsp)
    vmovdqa %ymm2, 112(%rsp)
    vmovdqa %ymm3, 144(%rsp)
    vmovdqa %ymm4, 176(%rsp)
    vmovdqa %ymm5, 208(%rsp)
    vmovdqa %ymm6, 240(%rsp)
    vmovdqa %ymm7, 272(%rsp)

    # Map arguments
    movq    %rdi, %rbx        # n
    movq    %rsi, %r13        # x1
    movq    %rdx, %r14        # x2
    movq    %rcx, %r15        # y_1
    movq    %r8,  %r12        # y_2
    movq    %r9,  %rbp        # A

    # Row stride in bytes = n * 8
    movq    %rbx, %r11
    salq    $3, %r11          # r11 = n * 8

    cmpq    $0, %rbx
    je      .Lfinish

    # ============================================================
    # Loop 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    # ============================================================
    movq    $0, %rax          # i = 0
.Lloop1_outer:
    # r10 = base_A_row = A + i * n * 8
    movq    %rax, %r10
    imulq   %rbx, %r10        # r10 = i * n
    salq    $3, %r10          # r10 = i * n * 8
    leaq    (%rbp,%r10), %r10 # r10 = A + i*n*8

    # rdx = x1_ptr = x1 + i * 8
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    (%r13,%rdx), %rdx

    vpxor   %xmm0, %xmm0, %xmm0

    movq    $0, %rcx          # j = 0
    movq    %rbx, %r9
    subq    $4, %r9           # r9 = n - 4

.Lloop1_inner_vec:
    cmpq    %r9, %rcx
    ja      .Lloop1_inner_tail

    # Load y_1[j..j+3]
    movq    %rcx, %r11
    salq    $3, %r11
    leaq    (%r15,%r11), %r11
    vmovupd (%r11), %ymm1

    # Load A[i*n + j .. j+3]
    movq    %rcx, %r11
    salq    $3, %r11
    leaq    (%r10,%r11), %r11
    vmovupd (%r11), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm1

    # Reduce to scalar sum
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    addq    $4, %rcx
    jmp     .Lloop1_inner_vec

.Lloop1_inner_tail:
    cmpq    %rbx, %rcx
    jae     .Lloop1_outer_done

    # Load y_1[j]
    movq    %rcx, %r11
    salq    $3, %r11
    leaq    (%r15,%r11), %r11
    vmovsd  (%r11), %xmm1

    # Load A[i*n + j]
    movq    %rcx, %r11
    salq    $3, %r11
    leaq    (%r10,%r11), %r11
    vmovsd  (%r11), %xmm2

    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    jmp     .Lloop1_inner_tail

.Lloop1_outer_done:
    vmovsd  (%rdx), %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lloop1_outer

    # ============================================================
    # Loop 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # ============================================================
    movq    $0, %rax          # i = 0
.Lloop2_outer:
    # rdx = x2_ptr = x2 + i * 8
    movq    %rax, %rdx
    salq    $3, %rdx
    leaq    (%r14,%rdx), %rdx

    # r10 = base_col_offset = A + i * 8
    movq    %rax, %r10
    salq    $3, %r10
    leaq    (%rbp,%r10), %r10

    vpxor   %xmm0, %xmm0, %xmm0

    movq    $0, %rcx          # j = 0
    movq    %rbx, %r9
    subq    $4, %r9           # r9 = n - 4

.Lloop2_inner_vec:
    cmpq    %r9, %rcx
    ja      .Lloop2_inner_tail

    # Compute 4 addresses and store in [rsp+304]
    # addr_k = r10 + (rcx + k) * r11, where r11 = n*8
    # We need r11 = n*8, but r11 is currently n*8 from earlier.
    # However, r11 may have been clobbered. Let's reload.
    movq    %rbx, %r11
    salq    $3, %r11          # r11 = n * 8 = stride

    # Compute base address for j = rcx
    movq    %rcx, %rsi
    imulq   %rbx, %rsi        # rsi = j * n
    salq    $3, %rsi          # rsi = j * n * 8
    leaq    (%r10,%rsi), %rsi # rsi = addr0

    # Store 4 addresses
    movq    %rsi, 304(%rsp)
    addq    %r11, %rsi
    movq    %rsi, 312(%rsp)
    addq    %r11, %rsi
    movq    %rsi, 320(%rsp)
    addq    %r11, %rsi
    movq    %rsi, 328(%rsp)

    # Load y_2[j..j+3]
    movq    %rcx, %r11
    salq    $3, %r11
    leaq    (%r12,%r11), %r11
    vmovupd (%r11), %ymm1

    # Gather A[j*n+i], A[(j+1)*n+i], A[(j+2)*n+i], A[(j+3)*n+i]
    vgatherqpd 304(%rsp), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm1

    # Reduce to scalar sum
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    addq    $4, %rcx
    jmp     .Lloop2_inner_vec

.Lloop2_inner_tail:
    cmpq    %rbx, %rcx
    jae     .Lloop2_outer_done

    # Load y_2[j]
    movq    %rcx, %r11
    salq    $3, %r11
    leaq    (%r12,%r11), %r11
    vmovsd  (%r11), %xmm1

    # Load A[j*n + i]
    movq    %rcx, %rsi
    imulq   %rbx, %rsi        # rsi = j * n
    salq    $3, %rsi          # rsi = j * n * 8
    leaq    (%r10,%rsi), %rsi
    vmovsd  (%rsi), %xmm2

    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    jmp     .Lloop2_inner_tail

.Lloop2_outer_done:
    vmovsd  (%rdx), %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Lloop2_outer

.Lfinish:
    # Restore YMM registers
    vmovdqa 48(%rsp), %ymm0
    vmovdqa 80(%rsp), %ymm1
    vmovdqa 112(%rsp), %ymm2
    vmovdqa 144(%rsp), %ymm3
    vmovdqa 176(%rsp), %ymm4
    vmovdqa 208(%rsp), %ymm5
    vmovdqa 240(%rsp), %ymm6
    vmovdqa 272(%rsp), %ymm7

    addq    $288, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mvt, .-mvt
