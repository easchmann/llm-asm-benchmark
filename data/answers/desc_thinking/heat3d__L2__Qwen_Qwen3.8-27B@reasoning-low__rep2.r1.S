    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $16, %rsp

    movq   %rdi, %r12       # r12 = tsteps
    movq   %rsi, %r13       # r13 = n
    movq   %rdx, %r14       # r14 = A
    movq   %rcx, %r15       # r15 = B

    # [rsp+0]  = n - 2
    leaq   -2(%r13), %rax
    movq   %rax, (%rsp)

    # [rsp+8]  = delta_after_j = 16 * n
    movq   %r13, %rax
    shlq   $4, %rax
    movq   %rax, 8(%rsp)

    # ymm0 = 0.125
    movabs $0x3FC0000000000000, %rax
    vmovq  %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0

.Ltstep:

    # ============ HALF STEP 1: read A, write B ============
    # byte_offset = (n*n + n + 1) * 8
    movq   %r13, %rax
    imulq  %r13, %rax
    addq   %r13, %rax
    incq   %rax
    shlq   $3, %rax

    leaq   (%r14,%rax), %rdi   # p_center = A[1,1,1]
    leaq   -8(%rdi), %rsi      # p_km1
    leaq   8(%rdi), %rdx       # p_kp1
    movq   %r13, %rcx
    imulq  %r13, %rcx
    shlq   $3, %rcx            # stride_i = n*n*8
    leaq   (%rdi,%rcx), %r8    # p_ip
    movq   %rdi, %r9
    subq   %rcx, %r9           # p_im
    movq   %r13, %rcx
    shlq   $3, %rcx            # stride_j = n*8
    leaq   (%rdi,%rcx), %r10   # p_jp
    movq   %rdi, %r11
    subq   %rcx, %r11          # p_jm
    leaq   (%r15,%rax), %rcx   # p_dst = B[1,1,1]

    movq   (%rsp), %rbp        # i-loop counter
.Li1:
    movq   (%rsp), %rbx        # j-loop counter
.Lj1:
    movq   (%rsp), %rax
    shrq   $2, %rax            # vec_count = (n-2)/4
.Lkvec1:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vaddpd  (%rdx), %ymm2, %ymm2
    vaddpd  (%r8), %ymm2, %ymm2
    vaddpd  (%r9), %ymm2, %ymm2
    vaddpd  (%r10), %ymm2, %ymm2
    vaddpd  (%r11), %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq   $32, %rdi
    addq   $32, %rsi
    addq   $32, %rdx
    addq   $32, %r8
    addq   $32, %r9
    addq   $32, %r10
    addq   $32, %r11
    addq   $32, %rcx
    decq   %rax
    jnz    .Lkvec1

    # Scalar tail
    movq   (%rsp), %rax
    andq   $3, %rax
    testq  %rax, %rax
    jz     .Lendk1
.Lkscal1:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vaddsd  (%r8), %xmm2, %xmm2
    vaddsd  (%r9), %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2
    vaddsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    addq   $8, %rdi
    addq   $8, %rsi
    addq   $8, %rdx
    addq   $8, %r8
    addq   $8, %r9
    addq   $8, %r10
    addq   $8, %r11
    addq   $8, %rcx
    decq   %rax
    jnz    .Lkscal1
.Lendk1:

    # Advance pointers by 16 bytes (2 elements) to next j-row
    addq   $16, %rdi
    addq   $16, %rsi
    addq   $16, %rdx
    addq   $16, %r8
    addq   $16, %r9
    addq   $16, %r10
    addq   $16, %r11
    addq   $16, %rcx
    decq   %rbx
    jnz    .Lj1

    # Advance pointers by delta_after_j = 16*n to next i-row
    movq   8(%rsp), %rax
    addq   %rax, %rdi
    addq   %rax, %rsi
    addq   %rax, %rdx
    addq   %rax, %r8
    addq   %rax, %r9
    addq   %rax, %r10
    addq   %rax, %r11
    addq   %rax, %rcx
    decq   %rbp
    jnz    .Li1

    # ============ HALF STEP 2: read B, write A ============
    movq   %r13, %rax
    imulq  %r13, %rax
    addq   %r13, %rax
    incq   %rax
    shlq   $3, %rax

    leaq   (%r15,%rax), %rdi   # p_center = B[1,1,1]
    leaq   -8(%rdi), %rsi
    leaq   8(%rdi), %rdx
    movq   %r13, %rcx
    imulq  %r13, %rcx
    shlq   $3, %rcx
    leaq   (%rdi,%rcx), %r8
    movq   %rdi, %r9
    subq   %rcx, %r9
    movq   %r13, %rcx
    shlq   $3, %rcx
    leaq   (%rdi,%rcx), %r10
    movq   %rdi, %r11
    subq   %rcx, %r11
    leaq   (%r14,%rax), %rcx   # p_dst = A[1,1,1]

    movq   (%rsp), %rbp
.Li2:
    movq   (%rsp), %rbx
.Lj2:
    movq   (%rsp), %rax
    shrq   $2, %rax
.Lkvec2:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vaddpd  (%rdx), %ymm2, %ymm2
    vaddpd  (%r8), %ymm2, %ymm2
    vaddpd  (%r9), %ymm2, %ymm2
    vaddpd  (%r10), %ymm2, %ymm2
    vaddpd  (%r11), %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq   $32, %rdi
    addq   $32, %rsi
    addq   $32, %rdx
    addq   $32, %r8
    addq   $32, %r9
    addq   $32, %r10
    addq   $32, %r11
    addq   $32, %rcx
    decq   %rax
    jnz    .Lkvec2

    movq   (%rsp), %rax
    andq   $3, %rax
    testq  %rax, %rax
    jz     .Lendk2
.Lkscal2:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%rsi), %xmm2
    vaddsd  (%rdx), %xmm2, %xmm2
    vaddsd  (%r8), %xmm2, %xmm2
    vaddsd  (%r9), %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2
    vaddsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    addq   $8, %rdi
    addq   $8, %rsi
    addq   $8, %rdx
    addq   $8, %r8
    addq   $8, %r9
    addq   $8, %r10
    addq   $8, %r11
    addq   $8, %rcx
    decq   %rax
    jnz    .Lkscal2
.Lendk2:

    # Advance pointers by 16 bytes to next j-row
    addq   $16, %rdi
    addq   $16, %rsi
    addq   $16, %rdx
    addq   $16, %r8
    addq   $16, %r9
    addq   $16, %r10
    addq   $16, %r11
    addq   $16, %rcx
    decq   %rbx
    jnz    .Lj2

    # Advance pointers by delta_after_j to next i-row
    movq   8(%rsp), %rax
    addq   %rax, %rdi
    addq   %rax, %rsi
    addq   %rax, %rdx
    addq   %rax, %r8
    addq   %rax, %r9
    addq   %rax, %r10
    addq   %rax, %r11
    addq   %rax, %rcx
    decq   %rbp
    jnz    .Li2

    decq   %r12
    jnz    .Ltstep

    # Epilogue
    addq   $16, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size heat3d, .-heat3d
