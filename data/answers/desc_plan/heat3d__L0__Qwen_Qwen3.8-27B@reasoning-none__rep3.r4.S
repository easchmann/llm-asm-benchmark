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

    # Allocate stack: 352 bytes (320 for ymm6-15 + 32 padding)
    # After 6 pushes, rsp is 16-byte aligned (48 bytes total, divisible by 16)
    # subq $352: 352 is divisible by 16, so rsp remains 16-byte aligned
    subq    $352, %rsp

    # Save callee-saved YMM registers (ymm6 through ymm15)
    # For each: save lower 128 bits, extract upper 128 bits, save that
    # Use %xmm0 as temporary for extraction

    # ymm6 -> offset 0
    movdqu  %xmm6, 0(%rsp)
    vextractf128 $1, %ymm6, %xmm0
    movdqu  %xmm0, 16(%rsp)

    # ymm7 -> offset 32
    movdqu  %xmm7, 32(%rsp)
    vextractf128 $1, %ymm7, %xmm0
    movdqu  %xmm0, 48(%rsp)

    # ymm8 -> offset 64
    movdqu  %xmm8, 64(%rsp)
    vextractf128 $1, %ymm8, %xmm0
    movdqu  %xmm0, 80(%rsp)

    # ymm9 -> offset 96
    movdqu  %xmm9, 96(%rsp)
    vextractf128 $1, %ymm9, %xmm0
    movdqu  %xmm0, 112(%rsp)

    # ymm10 -> offset 128
    movdqu  %xmm10, 128(%rsp)
    vextractf128 $1, %ymm10, %xmm0
    movdqu  %xmm0, 144(%rsp)

    # ymm11 -> offset 160
    movdqu  %xmm11, 160(%rsp)
    vextractf128 $1, %ymm11, %xmm0
    movdqu  %xmm0, 176(%rsp)

    # ymm12 -> offset 192
    movdqu  %xmm12, 192(%rsp)
    vextractf128 $1, %ymm12, %xmm0
    movdqu  %xmm0, 208(%rsp)

    # ymm13 -> offset 224
    movdqu  %xmm13, 224(%rsp)
    vextractf128 $1, %ymm13, %xmm0
    movdqu  %xmm0, 240(%rsp)

    # ymm14 -> offset 256
    movdqu  %xmm14, 256(%rsp)
    vextractf128 $1, %ymm14, %xmm0
    movdqu  %xmm0, 272(%rsp)

    # ymm15 -> offset 288
    movdqu  %xmm15, 288(%rsp)
    vextractf128 $1, %ymm15, %xmm0
    movdqu  %xmm0, 304(%rsp)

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
    movdqu  (%rax), %xmm0
    movdqu  16(%rax), %xmm1
    vinsertf128 $1, %xmm1, %xmm0, %ymm0

    # xm1: A[i-1][j][k..k+3] = rax - rbx
    leaq    (%rax, -%rbx), %rdx
    movdqu  (%rdx), %xmm1
    movdqu  16(%rdx), %xmm2
    vinsertf128 $1, %xmm2, %xmm1, %ymm1

    # xp1: A[i+1][j][k..k+3] = rax + rbx
    leaq    (%rax, %rbx), %rdx
    movdqu  (%rdx), %xmm2
    movdqu  16(%rdx), %xmm3
    vinsertf128 $1, %xmm3, %xmm2, %ymm2

    # ym1: A[i][j-1][k..k+3] = rax - rbp
    leaq    (%rax, -%rbp), %rdx
    movdqu  (%rdx), %xmm3
    movdqu  16(%rdx), %xmm4
    vinsertf128 $1, %xmm4, %xmm3, %ymm3

    # yp1: A[i][j+1][k..k+3] = rax + rbp
    leaq    (%rax, %rbp), %rdx
    movdqu  (%rdx), %xmm4
    movdqu  16(%rdx), %xmm5
    vinsertf128 $1, %xmm5, %xmm4, %ymm4

    # zm1: A[i][j][k-1..k+2] = rax - 8
    leaq    (%rax, -8), %rdx
    movdqu  (%rdx), %xmm5
    movdqu  16(%rdx), %xmm6
    vinsertf128 $1, %xmm6, %xmm5, %ymm5

    # zp1: A[i][j][k+1..k+4] = rax + 8
    leaq    (%rax, 8), %rdx
    movdqu  (%rdx), %xmm6
    movdqu  16(%rdx), %xmm7
    vinsertf128 $1, %xmm7, %xmm6, %ymm6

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
    movdqu  %xmm1, (%rcx)
    vextractf128 $1, %ymm1, %xmm2
    movdqu  %xmm2, 16(%rcx)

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
    leaq    (%rax, -%rbx), %rdx
    movsd   (%rdx), %xmm1      # xm1
    leaq    (%rax, %rbx), %rdx
    movsd   (%rdx), %xmm2      # xp1
    leaq    (%rax, -%rbp), %rdx
    movsd   (%rdx), %xmm3      # ym1
    leaq    (%rax, %rbp), %rdx
    movsd   (%rdx), %xmm4      # yp1
    leaq    (%rax, -8), %rdx
    movsd   (%rdx), %xmm5      # zm1
    leaq    (%rax, 8), %rdx
    movsd   (%rdx), %xmm6      # zp1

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
    # offset difference = n^2 - (n-2)*n = 2n elements = 16n bytes = 2*rbx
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
    movdqu  (%rax), %xmm0
    movdqu  16(%rax), %xmm1
    vinsertf128 $1, %xmm1, %xmm0, %ymm0

    # xm1: B[i-1][j][k..k+3]
    leaq    (%rax, -%rbx), %rdx
    movdqu  (%rdx), %xmm1
    movdqu  16(%rdx), %xmm2
    vinsertf128 $1, %xmm2, %xmm1, %ymm1

    # xp1: B[i+1][j][k..k+3]
    leaq    (%rax, %rbx), %rdx
    movdqu  (%rdx), %xmm2
    movdqu  16(%rdx), %xmm3
    vinsertf128 $1, %xmm3, %xmm2, %ymm2

    # ym1: B[i][j-1][k..k+3]
    leaq    (%rax, -%rbp), %rdx
    movdqu  (%rdx), %xmm3
    movdqu  16(%rdx), %xmm4
    vinsertf128 $1, %xmm4, %xmm3, %ymm3

    # yp1: B[i][j+1][k..k+3]
    leaq    (%rax, %rbp), %rdx
    movdqu  (%rdx), %xmm4
    movdqu  16(%rdx), %xmm5
    vinsertf128 $1, %xmm5, %xmm4, %ymm4

    # zm1: B[i][j][k-1..k+2]
    leaq    (%rax, -8), %rdx
    movdqu  (%rdx), %xmm5
    movdqu  16(%rdx), %xmm6
    vinsertf128 $1, %xmm6, %xmm5, %ymm5

    # zp1: B[i][j][k+1..k+4]
    leaq    (%rax, 8), %rdx
    movdqu  (%rdx), %xmm6
    movdqu  16(%rdx), %xmm7
    vinsertf128 $1, %xmm7, %xmm6, %ymm6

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
    movdqu  %xmm1, (%rcx)
    vextractf128 $1, %ymm1, %xmm2
    movdqu  %xmm2, 16(%rcx)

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
    leaq    (%rax, -%rbx), %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax, %rbx), %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax, -%rbp), %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax, %rbp), %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax, -8), %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax, 8), %rdx
    movsd   (%rdx), %xmm6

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
    # For each: load lower 128 bits, load upper 128 bits into temp, insert into upper half

    # Restore ymm6:
    movdqu  0(%rsp), %xmm6
    movdqu  16(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm6, %ymm6

    # Restore ymm7:
    movdqu  32(%rsp), %xmm7
    movdqu  48(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm7, %ymm7

    # Restore ymm8:
    movdqu  64(%rsp), %xmm8
    movdqu  80(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm8, %ymm8

    # Restore ymm9:
    movdqu  96(%rsp), %xmm9
    movdqu  112(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm9, %ymm9

    # Restore ymm10:
    movdqu  128(%rsp), %xmm10
    movdqu  144(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm10, %ymm10

    # Restore ymm11:
    movdqu  160(%rsp), %xmm11
    movdqu  176(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm11, %ymm11

    # Restore ymm12:
    movdqu  192(%rsp), %xmm12
    movdqu  208(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm12, %ymm12

    # Restore ymm13:
    movdqu  224(%rsp), %xmm13
    movdqu  240(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm13, %ymm13

    # Restore ymm14:
    movdqu  256(%rsp), %xmm14
    movdqu  272(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm14, %ymm14

    # Restore ymm15:
    movdqu  288(%rsp), %xmm15
    movdqu  304(%rsp), %xmm0
    vinsertf128 $1, %xmm0, %xmm15, %ymm15

    addq    $352, %rsp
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
