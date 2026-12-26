    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = q (const double*)
     *   xmm0 = dx
     *   xmm1 = cfl
     */

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Compute 1/dx = lambda
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    movsd .L_one(%rip), %xmm0
    divsd %xmm2, %xmm0          // xmm0 = lambda

    // Keep lambda and cfl in registers for later
    movq %rdi, %rcx             // n
    movq %rsi, %rdx             // q

    // R* = 0.0
    xorpd %xmm4, %xmm4

    // If n <= 0, return DBL_MAX (but n >= 1 per spec)
    testq %rcx, %rcx
    jle .Lzero_case

    // Compute end pointer: q + n*56
    imulq $56, %rcx, %rax
    addq %rdx, %rax
    movq %rax, %r11             // r11 = end pointer (one past last cell)

    // Vectorised loop processing 4 cells at a time (only if n >= 4)
    cmpq $4, %rcx
    jl .Lscalar_start

    // Number of vector iterations: n / 4
    movq %rcx, %rax
    shrq $2, %rax               // rax = n/4
    imulq $224, %rax, %rax      // each iteration advances 4 cells = 224 bytes
    addq %rdx, %rax
    movq %rax, %r10             // r10 = end of vector region

.Lvector_loop:
    cmpq %r10, %rdx
    jae .Lpost_vector

    // Load 4 cells (each cell is 56 bytes, 7 doubles)
    vmovupd (%rdx), %ymm0       // rho
    vmovupd 8(%rdx), %ymm1      // u (x-velocity)
    vmovupd 32(%rdx), %ymm2     // p
    vmovupd 40(%rdx), %ymm3     // gamma

    // a^2 = gamma * p / rho
    vmulpd %ymm3, %ymm2, %ymm2
    vdivpd %ymm0, %ymm2, %ymm2

    // a = sqrt(a^2)
    vsqrtpd %ymm2, %ymm2

    // |u| (clear sign bit)
    vandpd .L_absmask(%rip), %ymm1, %ymm1

    // s = |u| + a
    vaddpd %ymm1, %ymm2, %ymm2

    // R = s * lambda
    vbroadcastsd %xmm0, %ymm5   // lambda
    vmulpd %ymm5, %ymm2, %ymm2

    // Update R* = max(R*, each of the 4 R values)
    // We need to compare each lane with xmm4
    // Extract lanes and update scalar maximum

    // lane 0
    vmovq %xmm2, %rax
    vmovq %rax, %xmm7
    ucomisd %xmm4, %xmm7
    jbe .Lno_update0
    movapd %xmm7, %xmm4
.Lno_update0:

    // lane 1
    vpextrq $1, %xmm2, %rax
    vmovq %rax, %xmm7
    ucomisd %xmm4, %xmm7
    jbe .Lno_update1
    movapd %xmm7, %xmm4
.Lno_update1:

    // lanes 2 and 3 are in the upper 128 bits of ymm2
    vextractf128 $1, %ymm2, %xmm7

    // lane 2
    vmovq %xmm7, %rax
    vmovq %rax, %xmm8
    ucomisd %xmm4, %xmm8
    jbe .Lno_update2
    movapd %xmm8, %xmm4
.Lno_update2:

    // lane 3
    vpextrq $1, %xmm7, %rax
    vmovq %rax, %xmm8
    ucomisd %xmm4, %xmm8
    jbe .Lno_update3
    movapd %xmm8, %xmm4
.Lno_update3:

    addq $224, %rdx
    jmp .Lvector_loop

.Lpost_vector:
    // scalar handling for remaining cells (0 to 3)
.Lscalar_start:
    cmpq %r11, %rdx
    jae .Ldone

.Lscalar_loop:
    movsd (%rdx), %xmm5         // rho
    movsd 8(%rdx), %xmm6        // u
    movsd 32(%rdx), %xmm7       // p
    movsd 40(%rdx), %xmm8       // gamma (use xmm8 to preserve lambda)

    mulsd %xmm8, %xmm7          // gamma * p
    divsd %xmm5, %xmm7          // a^2
    sqrtsd %xmm7, %xmm7         // a

    movsd %xmm6, %xmm9
    andpd .L_absmask(%rip), %xmm9   // |u|
    addsd %xmm9, %xmm7          // s

    // lambda is still in xmm0 (scalar)
    mulsd %xmm0, %xmm7          // R

    ucomisd %xmm4, %xmm7
    jbe .Lskip
    movapd %xmm7, %xmm4
.Lskip:

    addq $56, %rdx
    cmpq %r11, %rdx
    jl .Lscalar_loop

.Ldone:
    // if R* == 0 -> DBL_MAX, else cfl / R*
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    je .Lzero_case

    // cfl is in xmm1 (still preserved)
    movsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    jmp .Lreturn

.Lzero_case:
    movsd .L_dblmax(%rip), %xmm0

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.L_one:
    .double 1.0
.L_absmask:
    .long 0xffffffff, 0x7fffffff
    .long 0xffffffff, 0x7fffffff
    .long 0xffffffff, 0x7fffffff
    .long 0xffffffff, 0x7fffffff
.L_dblmax:
    .double 1.7976931348623157e+308

    .text
    .size spark_cfldt, .-spark_cfldt
