    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # row_stride = n * 8
    movq    %r13, %rbx
    shlq    $3, %rbx

    # 0.2 constant
    movsd   .L_C0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # row_limit = n - 2
    leaq    -2(%r13), %rbp

    testq   %r12, %r12
    jle     .L_done

.L_tstep_loop:

    # ---- pass 1 : B from A ----
    movq    $1, %r8              # i = 1
    cmpq    %rbp, %r8
    jg      .L_B_done

.L_B_row:
    # compute row pointers
    movq    %r8, %r10
    imulq   %rbx, %r10           # i*stride
    leaq    (%r14,%r10), %r11    # A_cur
    leaq    (%r15,%r10), %rcx    # B_cur
    movq    %r11, %rsi
    subq    %rbx, %rsi           # A_prev
    movq    %r11, %rdi
    addq    %rbx, %rdi           # A_next

    movq    %rbp, %r9            # col_limit = n-2
    movq    $1, %rax             # j = 1

    leaq    -3(%r9), %r10        # vector threshold = n-5
    cmpq    %r10, %rax
    jg      .L_B_scalar_start

.L_B_vec_loop:
    movq    %rax, %rdx
    shlq    $3, %rdx             # j*8

    vmovupd (%r11,%rdx), %ymm1   # A[i][j]
    vmovupd (%rsi,%rdx), %ymm2   # A[i-1][j]
    vmovupd (%rdi,%rdx), %ymm3   # A[i+1][j]
    vmovupd -8(%r11,%rdx), %ymm4 # A[i][j-1]
    vmovupd 8(%r11,%rdx), %ymm5  # A[i][j+1]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rcx,%rdx)   # B[i][j] = result

    addq    $4, %rax
    leaq    -3(%r9), %r10
    cmpq    %r10, %rax
    jle     .L_B_vec_loop

.L_B_scalar_start:
    cmpq    %r9, %rax
    jg      .L_B_row_done

.L_B_scalar_loop:
    movq    %rax, %rdx
    shlq    $3, %rdx

    movsd   (%r11,%rdx), %xmm1
    movsd   (%rsi,%rdx), %xmm2
    movsd   (%rdi,%rdx), %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    movsd   -8(%r11,%rdx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   8(%r11,%rdx), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%rdx)

    incq    %rax
    cmpq    %r9, %rax
    jle     .L_B_scalar_loop

.L_B_row_done:
    incq    %r8
    cmpq    %rbp, %r8
    jle     .L_B_row

.L_B_done:

    # ---- pass 2 : A from B ----
    movq    $1, %r8              # i = 1
    cmpq    %rbp, %r8
    jg      .L_A_done

.L_A_row:
    movq    %r8, %r10
    imulq   %rbx, %r10
    leaq    (%r15,%r10), %r11    # B_cur
    leaq    (%r14,%r10), %rcx    # A_cur
    movq    %r11, %rsi
    subq    %rbx, %rsi           # B_prev
    movq    %r11, %rdi
    addq    %rbx, %rdi           # B_next

    movq    %rbp, %r9            # col_limit
    movq    $1, %rax             # j = 1

    leaq    -3(%r9), %r10
    cmpq    %r10, %rax
    jg      .L_A_scalar_start

.L_A_vec_loop:
    movq    %rax, %rdx
    shlq    $3, %rdx

    vmovupd (%r11,%rdx), %ymm1   # B[i][j]
    vmovupd (%rsi,%rdx), %ymm2   # B[i-1][j]
    vmovupd (%rdi,%rdx), %ymm3   # B[i+1][j]
    vmovupd -8(%r11,%rdx), %ymm4 # B[i][j-1]
    vmovupd 8(%r11,%rdx), %ymm5  # B[i][j+1]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rcx,%rdx)   # A[i][j] = result

    addq    $4, %rax
    leaq    -3(%r9), %r10
    cmpq    %r10, %rax
    jle     .L_A_vec_loop

.L_A_scalar_start:
    cmpq    %r9, %rax
    jg      .L_A_row_done

.L_A_scalar_loop:
    movq    %rax, %rdx
    shlq    $3, %rdx

    movsd   (%r11,%rdx), %xmm1
    movsd   (%rsi,%rdx), %xmm2
    movsd   (%rdi,%rdx), %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    movsd   -8(%r11,%rdx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   8(%r11,%rdx), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%rdx)

    incq    %rax
    cmpq    %r9, %rax
    jle     .L_A_scalar_loop

.L_A_row_done:
    incq    %r8
    cmpq    %rbp, %r8
    jle     .L_A_row

.L_A_done:

    decq    %r12
    jnz     .L_tstep_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.L_C0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
