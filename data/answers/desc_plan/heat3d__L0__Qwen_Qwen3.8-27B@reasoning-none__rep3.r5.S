# heat3d - x86-64 AVX implementation
# GNU assembler, AT&T syntax, x86-64 Linux, System V

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Allocate stack: 320 bytes for ymm6-ymm15 (10 * 32 bytes)
    # After 6 pushes (48 bytes), rsp is 16-byte aligned. 320 is divisible by 16.
    subq    $320, %rsp

    # Save callee-saved YMM registers (ymm6 through ymm15)
    # Store full 32 bytes each using movdqu
    movdqu  %ymm6,  0(%rsp)
    movdqu  %ymm7, 32(%rsp)
    movdqu  %ymm8, 64(%rsp)
    movdqu  %ymm9, 96(%rsp)
    movdqu  %ymm10, 128(%rsp)
    movdqu  %ymm11, 160(%rsp)
    movdqu  %ymm12, 192(%rsp)
    movdqu  %ymm13, 224(%rsp)
    movdqu  %ymm14, 256(%rsp)
    movdqu  %ymm15, 288(%rsp)

    # Save arguments
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B
    # %rdi = tsteps

    # Check if we need to do anything
    testq   %rdi, %rdi
    jle     .Ldone

    # Compute constants
    # %rbx = n * 8 (j-stride in bytes)
    movq    %r14, %rbx
    shlq    $3, %rbx

    # %rbp = n * n * 8 (i-stride in bytes)
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    %rax, %rbp

    # base_offset = (n*n + n + 1) * 8 = rbp + rbx + 8
    movq    %rbp, %r15
    addq    %rbx, %r15
    addq    $8, %r15

    # %r8 = n - 2 (number of interior elements in each dimension)
    movq    %r14, %r8
    subq    $2, %r8

    # Load constant 0.125 into ymm8
    movsd   .LC0, %xmm8
    vinsertf128 $1, %xmm8, %xmm8, %ymm8

    # Load constant 6.0 into ymm9
    movsd   .LC1, %xmm9
    vinsertf128 $1, %xmm9, %xmm9, %ymm9

.Louter_loop:
    # -------------------------------------------------------
    # First half: B = f(A)
    # -------------------------------------------------------
    leaq    (%r12, %r15), %r10    # %r10 = A + base_offset
    leaq    (%r13, %r15), %r11    # %r11 = B + base_offset

    movq    %r8, %r9               # i counter (n-2 iterations)

.Li_loop_B:
    movq    %r10, %rax             # %rax = A[i][j=1][k=1]
    movq    %r11, %rcx             # %rcx = B[i][j=1][k=1]

    movq    %r8, %r10              # j counter

.Lj_loop_B:
    # Vector part: process 4 doubles at a time
    movq    %r8, %rdx
    shrq    $2, %rdx

    testq   %rdx, %rdx
    jz      .Ltail_B

.Lvec_loop_B:
    # Load center: A[i][j][k..k+3] from %rax
    vmovupd (%rax), %ymm0

    # xm1: A[i-1][j][k..k+3] = rax - rbx
    leaq    (%rax, -%rbx), %r11
    vmovupd (%r11), %ymm1

    # xp1: A[i+1][j][k..k+3] = rax + rbx
    leaq    (%rax, %rbx), %r11
    vmovupd (%r11), %ymm2

    # ym1: A[i][j-1][k..k+3] = rax - rbp
    leaq    (%rax, -%rbp), %r11
    vmovupd (%r11), %ymm3

    # yp1: A[i][j+1][k..k+3] = rax + rbp
    leaq    (%rax, %rbp), %r11
    vmovupd (%r11), %ymm4

    # zm1: A[i][j][k-1..k+2] = rax - 8
    leaq    (%rax, -8), %r11
    vmovupd (%r11), %ymm5

    # zp1: A[i][j][k+1..k+4] = rax + 8
    leaq    (%rax, 8), %r11
    vmovupd (%r11), %ymm6

    # Compute: sum of all 6 neighbors
    vaddpd  %ymm2, %ymm1, %ymm7      # ymm7 = xm1 + xp1
    vaddpd  %ymm4, %ymm3, %ymm1      # ymm1 = ym1 + yp1
    vaddpd  %ymm6, %ymm5, %ymm3      # ymm3 = zm1 + zp1
    vaddpd  %ymm1, %ymm7, %ymm1      # ymm1 = (xm1+xp1) + (ym1+yp1)
    vaddpd  %ymm3, %ymm1, %ymm1      # ymm1 = sum of all 6 neighbors

    # result = 0.125 * (sum - 6*center) + center
    vmulpd  %ymm9, %ymm0, %ymm2      # ymm2 = 6.0 * center
    vsubpd  %ymm2, %ymm1, %ymm1      # ymm1 = sum - 6*center
    vmulpd  %ymm8, %ymm1, %ymm1      # ymm1 = 0.125 * (sum - 6*center)
    vaddpd  %ymm0, %ymm1, %ymm1      # ymm1 = center + result

    # Store to B
    vmovupd %ymm1, (%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jne     .Lvec_loop_B

.Ltail_B:
    # Scalar tail: process remaining (n-2) % 4 elements
    movq    %r8, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lend_k_B

.Ltail_loop_B:
    movsd   (%rax), %xmm0      # center
    leaq    (%rax, -%rbx), %r11
    movsd   (%r11), %xmm1      # xm1
    leaq    (%rax, %rbx), %r11
    movsd   (%r11), %xmm2      # xp1
    leaq    (%rax, -%rbp), %r11
    movsd   (%r11), %xmm3      # ym1
    leaq    (%rax, %rbp), %r11
    movsd   (%r11), %xmm4      # yp1
    leaq    (%rax, -8), %r11
    movsd   (%r11), %xmm5      # zm1
    leaq    (%rax, 8), %r11
    movsd   (%r11), %xmm6      # zp1

    # sum = xm1 + xp1 + ym1 + yp1 + zm1 + zp1
    addsd   %xmm2, %xmm1       # xm1 + xp1
    addsd   %xmm4, %xmm3       # ym1 + yp1
    addsd   %xmm6, %xmm5       # zm1 + zp1
    addsd   %xmm3, %xmm1       # (xm1+xp1) + (ym1+yp1)
    addsd   %xmm5, %xmm1       # sum

    # sum - 6*center
    movsd   %xmm0, %xmm7
    mulsd   .LC1, %xmm7        # 6*center
    subsd   %xmm7, %xmm1       # sum - 6*center

    # 0.125 * (sum - 6*center) + center
    mulsd   .LC0, %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jne     .Ltail_loop_B

.Lend_k_B:
    # Advance j pointers
    addq    %rbx, %rax
    addq    %rbx, %rcx
    decq    %r10
    jne     .Lj_loop_B

    # Advance i pointers: move from (i, j=n-2) to (i+1, j=1)
    # offset difference = 2n elements = 16n bytes = 2*rbx
    leaq    (%rbx, 2), %rdx
    addq    %rdx, %r10
    addq    %rdx, %r11

    decq    %r9
    jne     .Li_loop_B

    # -------------------------------------------------------
    # Second half: A = f(B)
    # -------------------------------------------------------
    leaq    (%r12, %r15), %r10    # A base (dest)
    leaq    (%r13, %r15), %r11    # B base (src)

    movq    %r8, %r9               # i counter

.Li_loop_A:
    movq    %r11, %rax             # %rax = B[i][j=1][k=1] (source)
    movq    %r10, %rcx             # %rcx = A[i][j=1][k=1] (dest)

    movq    %r8, %r10              # j counter

.Lj_loop_A:
    movq    %r8, %rdx
    shrq    $2, %rdx

    testq   %rdx, %rdx
    jz      .Ltail_A

.Lvec_loop_A:
    # Load center from B
    vmovupd (%rax), %ymm0

    # xm1: B[i-1][j][k..k+3]
    leaq    (%rax, -%rbx), %r11
    vmovupd (%r11), %ymm1

    # xp1: B[i+1][j][k..k+3]
    leaq    (%rax, %rbx), %r11
    vmovupd (%r11), %ymm2

    # ym1: B[i][j-1][k..k+3]
    leaq    (%rax, -%rbp), %r11
    vmovupd (%r11), %ymm3

    # yp1: B[i][j+1][k..k+3]
    leaq    (%rax, %rbp), %r11
    vmovupd (%r11), %ymm4

    # zm1: B[i][j][k-1..k+2]
    leaq    (%rax, -8), %r11
    vmovupd (%r11), %ymm5

    # zp1: B[i][j][k+1..k+4]
    leaq    (%rax, 8), %r11
    vmovupd (%r11), %ymm6

    # Compute
    vaddpd  %ymm2, %ymm1, %ymm7
    vaddpd  %ymm4, %ymm3, %ymm1
    vaddpd  %ymm6, %ymm5, %ymm3
    vaddpd  %ymm1, %ymm7, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    vmulpd  %ymm9, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    # Store to A
    vmovupd %ymm1, (%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jne     .Lvec_loop_A

.Ltail_A:
    movq    %r8, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lend_k_A

.Ltail_loop_A:
    movsd   (%rax), %xmm0
    leaq    (%rax, -%rbx), %r11
    movsd   (%r11), %xmm1
    leaq    (%rax, %rbx), %r11
    movsd   (%r11), %xmm2
    leaq    (%rax, -%rbp), %r11
    movsd   (%r11), %xmm3
    leaq    (%rax, %rbp), %r11
    movsd   (%r11), %xmm4
    leaq    (%rax, -8), %r11
    movsd   (%r11), %xmm5
    leaq    (%rax, 8), %r11
    movsd   (%r11), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    movsd   %xmm0, %xmm7
    mulsd   .LC1, %xmm7
    subsd   %xmm7, %xmm1
    mulsd   .LC0, %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jne     .Ltail_loop_A

.Lend_k_A:
    addq    %rbx, %rax
    addq    %rbx, %rcx
    decq    %r10
    jne     .Lj_loop_A

    leaq    (%rbx, 2), %rdx
    addq    %rdx, %r10
    addq    %rdx, %r11

    decq    %r9
    jne     .Li_loop_A

    # Decrement tsteps
    decq    %rdi
    jne     .Louter_loop

.Ldone:
    # Restore callee-saved YMM registers
    movdqu  0(%rsp), %ymm6
    movdqu  32(%rsp), %ymm7
    movdqu  64(%rsp), %ymm8
    movdqu  96(%rsp), %ymm9
    movdqu  128(%rsp), %ymm10
    movdqu  160(%rsp), %ymm11
    movdqu  192(%rsp), %ymm12
    movdqu  224(%rsp), %ymm13
    movdqu  256(%rsp), %ymm14
    movdqu  288(%rsp), %ymm15

    addq    $320, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
    .p2align 3
.LC0:
    .double 0.125
.LC1:
    .double 6.0

    .size heat3d, .-heat3d
