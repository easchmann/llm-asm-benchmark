/* spark_cfldt — compute CFL timestep */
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

    // Save callee-saved registers we'll use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Compute 1/dx
    movsd %xmm0, %xmm2          // xmm2 = dx
    movsd %xmm1, %xmm3          // xmm3 = cfl
    movsd .L_one(%rip), %xmm0   // xmm0 = 1.0
    divsd %xmm2, %xmm0          // xmm0 = 1/dx = lambda

    // Store lambda and cfl in registers we can keep
    vmovq %xmm0, %r8            // r8 = lambda (integer bits)
    vmovq %xmm3, %r9            // r9 = cfl (integer bits)

    // Initialize R* = 0.0
    xorpd %xmm4, %xmm4          // xmm4 = 0.0  (R*)

    // n in rcx, q pointer in rdx
    movq %rdi, %rcx
    movq %rsi, %rdx

    // Check if n >= 4 for vector path
    cmpq $4, %rcx
    jl .Lscalar_tail

    // Vectorized AVX2 loop: process 4 cells at a time
    movq %rcx, %rax
    andq $-4, %rax              // rax = floor(n/4)*4
    leaq (%rdx,%rax,8), %r10    // r10 = end pointer for vector section (in doubles, but we use byte offset)
    /* Actually need byte offset: 7 doubles per cell, so 56 bytes per cell */
    // compute byte offset: rax*56 = rax*8*7
    leaq (%rdx,%rax,8), %r10    // r10 = q + rax*8 (in doubles)
    leaq (%r10,%rax,48), %r10   // r10 = q + rax*8 + rax*48 = q + rax*56
    leaq (%rdx,%rcx,8), %r11    // r11 = q + n*8 (in doubles)
    leaq (%r11,%rcx,48), %r11   // r11 = q + n*8 + n*48 = q + n*56

.Lvector_loop:
    cmpq %r10, %rdx
    jae .Lpost_vector

    // Process 4 cells: load density, x-velocity, pressure, gamma
    // Cell i layout: [rho, u, v, w, p, gamma, e]
    // stride = 56 bytes = 7*8

    vmovupd (%rdx), %ymm0       // rho0..rho3 (4 doubles)
    vmovupd 8(%rdx), %ymm1      // u0..u3
    vmovupd 32(%rdx), %ymm2     // p0..p3
    vmovupd 40(%rdx), %ymm3     // gamma0..gamma3

    // Compute a^2 = gamma * p / rho
    vmulpd %ymm3, %ymm2, %ymm2  // gamma*p
    vdivpd %ymm0, %ymm2, %ymm2  // (gamma*p)/rho = a^2

    // a = sqrt(a^2)
    vsqrtpd %ymm2, %ymm2        // a

    // s = |u| + a
    vandpd .L_absmask(%rip), %ymm1, %ymm1   // |u|
    vaddpd %ymm1, %ymm2, %ymm2  // s = |u| + a

    // scale by lambda (1/dx)
    vbroadcastsd %xmm0, %ymm4   // ymm4 = lambda
    vmulpd %ymm4, %ymm2, %ymm2  // R_i = s * lambda

    // Compare with current R*: we need max of scalars
    // We'll extract each component and update R* scalar
    vmovupd %ymm2, %ymm5        // keep copy

    // Extract 4 doubles from ymm2 and update xmm4 (R*)
    vpextrq $0, %xmm2, %rax
    movq %rax, %xmm6
    ucomisd %xmm4, %xmm6
    jbe .Lno_update0
    movapd %xmm6, %xmm4
.Lno_update0:

    vpextrq $1, %xmm2, %rax
    movq %rax, %xmm6
    ucomisd %xmm4, %xmm6
    jbe .Lno_update1
    movapd %xmm6, %xmm4
.Lno_update1:

    vextractf128 $1, %ymm2, %xmm6
    vpextrq $0, %xmm6, %rax
    movq %rax, %xmm7
    ucomisd %xmm4, %xmm7
    jbe .Lno_update2
    movapd %xmm7, %xmm4
.Lno_update2:

    vpextrq $1, %xmm6, %rax
    movq %rax, %xmm7
    ucomisd %xmm4, %xmm7
    jbe .Lno_update3
    movapd %xmm7, %xmm4
.Lno_update3:

    // Advance pointer by 4 cells (56*4 = 224 bytes)
    addq $224, %rdx
    jmp .Lvector_loop

.Lpost_vector:
    // Handle remaining (0..3) cells scalar
    cmpq %r11, %rdx
    jae .Ldone

.Lscalar_tail:
.Lscalar_loop:
    // Process one cell
    movsd (%rdx), %xmm5         // rho
    movsd 8(%rdx), %xmm6        // u
    movsd 32(%rdx), %xmm7       // p
    movsd 40(%rdx), %xmm0       // gamma

    // a^2 = gamma*p/rho
    mulsd %xmm0, %xmm7          // gamma*p
    divsd %xmm5, %xmm7          // a^2
    sqrtsd %xmm7, %xmm7         // a

    // |u|
    movsd %xmm6, %xmm0
    andpd .L_absmask(%rip), %xmm0   // |u|
    addsd %xmm0, %xmm7          // s = |u| + a

    // R = s * lambda
    mulsd %xmm2, %xmm7          // xmm2 still has lambda (1/dx)

    // compare with R*
    ucomisd %xmm4, %xmm7
    jbe .Lskip
    movapd %xmm7, %xmm4
.Lskip:

    // next cell
    addq $56, %rdx
    cmpq %r11, %rdx
    jl .Lscalar_loop

.Ldone:
    // Now compute result: cfl / R* if R* != 0, else DBL_MAX
    // R* is in xmm4
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    je .Lzero_case

    // result = cfl / R*
    movq %r9, %xmm0             // cfl
    divsd %xmm4, %xmm0
    jmp .Lreturn

.Lzero_case:
    // return DBL_MAX
    movsd .L_dblmax(%rip), %xmm0

.Lreturn:
    // restore callee-saved registers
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
    .long 0xffffffff, 0x7fffffff, 0xffffffff, 0x7fffffff
    .long 0xffffffff, 0x7fffffff, 0xffffffff, 0x7fffffff
.L_dblmax:
    .double 1.7976931348623157e+308   /* DBL_MAX */

    .size spark_cfldt, .-spark_cfldt
