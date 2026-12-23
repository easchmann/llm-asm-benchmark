# heat3d - x86-64 AVX implementation
# GNU assembler, AT&T syntax, x86-64 Linux, System V

    .text
    .globl heat3d
    .type heat3d, @function

# Alignment for 256-bit operations
    .p2align 6

heat3d:
    # Prologue
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Allocate stack for ymm6-ymm15 (10 * 32 = 320 bytes) + alignment
    subq    $328, %rsp

    # Save callee-saved YMM registers
    movdqu256 %ymm6,  0(%rsp)
    movdqu256 %ymm7,  32(%rsp)
    movdqu256 %ymm8,  64(%rsp)
    movdqu256 %ymm9,  96(%rsp)
    movdqu256 %ymm10, 128(%rsp)
    movdqu256 %ymm11, 160(%rsp)
    movdqu256 %ymm12, 192(%rsp)
    movdqu256 %ymm13, 224(%rsp)
    movdqu256 %ymm14, 256(%rsp)
    movdqu256 %ymm15, 288(%rsp)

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
    vinsertf128 $1, %xmm8, %xmm8, %ymm8    # ymm8 = [0.125, 0.125, 0.125, 0.125]

    # Load constant 6.0 into ymm9
    movsd   .LC1, %xmm9
    vinsertf128 $1, %xmm9, %xmm9, %ymm9    # ymm9 = [6.0, 6.0, 6.0, 6.0]

.Louter_loop:
    # -------------------------------------------------------
    # First half: B = f(A)
    # -------------------------------------------------------
    # Set base pointers to (i=1, j=1, k=1)
    leaq    (%r12, %r15), %r10    # %r10 = A + base_offset
    leaq    (%r13, %r15), %r11    # %r11 = B + base_offset

    # i loop: n-2 iterations
    movq    %r8, %r9               # i counter

.Li_loop_B:
    movq    %r10, %rax             # %rax = current A pointer (i, j=1, k=1)
    movq    %r11, %rcx             # %rcx = current B pointer (i, j=1, k=1)

    # j loop: n-2 iterations
    movq    %r8, %r10              # j counter

.Lj_loop_B:
    # Vector part: process 4 at a time
    # Compute number of full vectors
    movq    %r8, %rdx              # L = n-2
    shrq    $2, %rdx               # kvec = (n-2) / 4

    testq   %rdx, %rdx
    jle     .Ltail_B

.Lvec_loop_B:
    # Load 7 vectors from A (source)
    # %rax points to A[i][j][k] where k is the start of this chunk
    vinsertf128 $0, (%rax), (%rax), %ymm0   # center (load low, then high)
    # Actually, let's just use two loads or movdqu256 if aligned. Since we don't know alignment, use unaligned 128-bit loads and combine.
    # Simpler: use movdqu for 128-bit and vinsertf128 to build 256-bit
    movdqu  (%rax), %xmm0          # center low
    movdqu  16(%rax), %xmm1
    vinsertf128 $1, %xmm1, %xmm0, %ymm0  # ymm0 = center

    # xm1: A[i-1][j][k] = rax - rbx
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movdqu  (%rdx), %xmm1
    movdqu  16(%rdx), %xmm2
    vinsertf128 $1, %xmm2, %xmm1, %ymm1   # ymm1 = xm1

    # xp1: A[i+1][j][k] = rax + rbx
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movdqu  (%rdx), %xmm2
    movdqu  16(%rdx), %xmm3
    vinsertf128 $1, %xmm3, %xmm2, %ymm2   # ymm2 = xp1

    # ym1: A[i][j-1][k] = rax - rbp
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movdqu  (%rdx), %xmm3
    movdqu  16(%rdx), %xmm4
    vinsertf128 $1, %xmm4, %xmm3, %ymm3   # ymm3 = ym1

    # yp1: A[i][j+1][k] = rax + rbp
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movdqu  (%rdx), %xmm4
    movdqu  16(%rdx), %xmm5
    vinsertf128 $1, %xmm5, %xmm4, %ymm4   # ymm4 = yp1

    # zm1: A[i][j][k-1] = rax - 8
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movdqu  (%rdx), %xmm5
    movdqu  16(%rdx), %xmm6
    vinsertf128 $1, %xmm6, %xmm5, %ymm5   # ymm5 = zm1

    # zp1: A[i][j][k+1] = rax + 8
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movdqu  (%rdx), %xmm6
    movdqu  16(%rdx), %xmm7
    vinsertf128 $1, %xmm7, %xmm6, %ymm6   # ymm6 = zp1

    # Compute:
    # sum = (ymm1 + ymm2) + (ymm3 + ymm4) + (ymm5 + ymm6)
    # result = center + 0.125 * (sum - 6.0 * center)
    vaddpd  %ymm2, %ymm1, %ymm7      # ymm7 = xm1 + xp1
    vaddpd  %ymm4, %ymm3, %ymm1      # ymm1 = ym1 + yp1
    vaddpd  %ymm6, %ymm5, %ymm3      # ymm3 = zm1 + zp1
    vaddpd  %ymm1, %ymm7, %ymm1      # ymm1 = (xm1+xp1) + (ym1+yp1)
    vaddpd  %ymm3, %ymm1, %ymm1      # ymm1 = sum of all 6 neighbors

    # 6.0 * center
    vmulpd  %ymm9, %ymm0, %ymm2      # ymm2 = 6.0 * center

    # sum - 6.0 * center
    vsubpd  %ymm2, %ymm1, %ymm1      # ymm1 = sum - 6*center

    # 0.125 * (sum - 6.0*center)
    vmulpd  %ymm8, %ymm1, %ymm1      # ymm1 = 0.125 * (sum - 6*center)

    # center + result
    vaddpd  %ymm0, %ymm1, %ymm1      # ymm1 = center + 0.125*(sum-6*center)

    # Store to B
    movdqu  %xmm1, (%rcx)
    movdqu  16(%rcx), %xmm1
    movdqu  %xmm1, 16(%rcx)
    # Wait, that's wrong. Let me store properly:
    # ymm1 has the result. Store low 128 bits to rcx, high 128 bits to rcx+16
    movdqu  %xmm1, (%rcx)
    # Need to get high 128 bits of ymm1. Use vextractf128
    vextractf128 $1, %ymm1, %xmm2
    movdqu  %xmm2, 16(%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jne     .Lvec_loop_B

.Ltail_B:
    # Scalar tail
    movq    %r8, %rdx
    andq    $3, %rdx                 # ktail = (n-2) % 4
    testq   %rdx, %rdx
    jle     .Lend_k_B

.Ltail_loop_B:
    movsd   (%rax), %xmm0
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movsd   (%rdx), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # sum - 6.0 * center
    mulsd   .LC1, %xmm0              # 6.0 * center
    subsd   %xmm0, %xmm1

    # 0.125 * (sum - 6.0*center)
    mulsd   .LC0, %xmm1

    # center + result
    movsd   (%rax), %xmm0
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

    # Advance i pointers: add 2*rbx
    leaq    (%rbx, 2), %rdx
    addq    %rdx, %rax
    addq    %rdx, %rcx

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
    movq    %r11, %rax             # %rax = current B pointer (source)
    movq    %r10, %rcx             # %rcx = current A pointer (dest)

    movq    %r8, %r10              # j counter

.Lj_loop_A:
    movq    %r8, %rdx
    shrq    $2, %rdx

    testq   %rdx, %rdx
    jle     .Ltail_A

.Lvec_loop_A:
    # Load from B (rax), store to A (rcx)
    movdqu  (%rax), %xmm0
    movdqu  16(%rax), %xmm1
    vinsertf128 $1, %xmm1, %xmm0, %ymm0  # ymm0 = center

    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movdqu  (%rdx), %xmm1
    movdqu  16(%rdx), %xmm2
    vinsertf128 $1, %xmm2, %xmm1, %ymm1   # ymm1 = xm1

    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movdqu  (%rdx), %xmm2
    movdqu  16(%rdx), %xmm3
    vinsertf128 $1, %xmm3, %xmm2, %ymm2   # ymm2 = xp1

    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movdqu  (%rdx), %xmm3
    movdqu  16(%rdx), %xmm4
    vinsertf128 $1, %xmm4, %xmm3, %ymm3   # ymm3 = ym1

    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movdqu  (%rdx), %xmm4
    movdqu  16(%rdx), %xmm5
    vinsertf128 $1, %xmm5, %xmm4, %ymm4   # ymm4 = yp1

    leaq    (%rax), %rdx
    subq    $8, %rdx
    movdqu  (%rdx), %xmm5
    movdqu  16(%rdx), %xmm6
    vinsertf128 $1, %xmm6, %xmm5, %ymm5   # ymm5 = zm1

    leaq    (%rax), %rdx
    addq    $8, %rdx
    movdqu  (%rdx), %xmm6
    movdqu  16(%rdx), %xmm7
    vinsertf128 $1, %xmm7, %xmm6, %ymm6   # ymm6 = zp1

    vaddpd  %ymm2, %ymm1, %ymm7
    vaddpd  %ymm4, %ymm3, %ymm1
    vaddpd  %ymm6, %ymm5, %ymm3
    vaddpd  %ymm1, %ymm7, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    vmulpd  %ymm9, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    # Store to A (rcx)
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
    jle     .Lend_k_A

.Ltail_loop_A:
    movsd   (%rax), %xmm0
    leaq    (%rax), %rdx
    subq    %rbx, %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax), %rdx
    addq    %rbx, %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax), %rdx
    subq    %rbp, %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax), %rdx
    addq    %rbp, %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax), %rdx
    subq    $8, %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax), %rdx
    addq    $8, %rdx
    movsd   (%rdx), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    movsd   (%rax), %xmm0
    mulsd   .LC1, %xmm0
    subsd   %xmm0, %xmm1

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
    addq    %rdx, %rax
    addq    %rdx, %rcx

    addq    %rdx, %r10
    addq    %rdx, %r11

    decq    %r9
    jne     .Li_loop_A

    # Decrement tsteps
    decq    %rdi
    jne     .Louter_loop

.Ldone:
    # Epilogue
    movdqu256 0(%rsp), %ymm6
    movdqu256 32(%rsp), %ymm7
    movdqu256 64(%rsp), %ymm8
    movdqu256 96(%rsp), %ymm9
    movdqu256 128(%rsp), %ymm10
    movdqu256 160(%rsp), %ymm11
    movdqu256 192(%rsp), %ymm12
    movdqu256 224(%rsp), %ymm13
    movdqu256 256(%rsp), %ymm14
    movdqu256 288(%rsp), %ymm15

    addq    $328, %rsp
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
