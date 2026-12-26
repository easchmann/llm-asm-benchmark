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

    // Keep lambda and cfl in integer registers
    vmovq %xmm0, %r8            // r8 = lambda (bits)
    vmovq %xmm3, %r9            // r9 = cfl (bits)

    // R* = 0.0
    xorpd %xmm4, %xmm4

    // rcx = n, rdx = q
    movq %rdi, %rcx
    movq %rsi, %rdx

    // if n < 4, go scalar
    cmpq $4, %rcx
    jl .Lscalar_tail

    // Vectorized AVX2 loop for 4 cells at a time
    movq %rcx, %rax
    andq $-4, %rax              // rax = floor(n/4)*4
    // end pointer for vector section: q + rax*56
    // Use imul to compute rax*56 = rax*(64-8) = rax*64 - rax*8
    leaq (%rdx,%rax,8), %r10    // r10 = q + rax*8
    shlq $3, %rax               // rax *= 8, now rax = rax*8
    leaq (%r10,%rax,8), %r10    // r10 = q + rax*8 + rax*8*8? No, wrong.
    // Let's do it properly: rax already = floor(n/4)*4
    // stride = 56 = 8*7, so end = q + (floor(n/4)*4)*56
    // Recompute: set rax = floor(n/4)*4, then rax *= 56
    movq %rcx, %rax
    andq $-4, %rax              // rax = floor(n/4)*4
    imulq $56, %rax, %rax       // rax *= 56
    addq %rdx, %rax             // rax = q + rax
    movq %rax, %r10             // r10 = end of vector section

    // end pointer for full array: q + n*56
    imulq $56, %rcx, %rax
    addq %rdx, %rax
    movq %rax, %r11             // r11 = end of all cells

    // Reset rdx to q for vector loop
    movq %rsi, %rdx

.Lvector_loop:
    cmpq %r10, %rdx
    jae .Lpost_vector

    // Load 4 cells
    vmovupd (%rdx), %ymm0       // rho0..rho3
    vmovupd 8(%rdx), %ymm1      // u0..u3
    vmovupd 32(%rdx), %ymm2     // p0..p3
    vmovupd 40(%rdx), %ymm3     // gamma0..gamma3

    // a^2 = gamma * p / rho
    vmulpd %ymm3, %ymm2, %ymm2
    vdivpd %ymm0, %ymm2, %ymm2

    // a = sqrt(a^2)
    vsqrtpd %ymm2, %ymm2

    // |u|
    vandpd .L_absmask(%rip), %ymm1, %ymm1

    // s = |u| + a
    vaddpd %ymm1, %ymm2, %ymm2

    // scale by lambda
    vbroadcastsd %xmm0, %ymm5   // lambda
    vmulpd %ymm5, %ymm2, %ymm2  // R_i

    // update R* = max(R*, R_i) for 4 values
    vmovupd %ymm2, %ymm6

    // extract lane 0
    vpextrq $0, %xmm6, %rax
    vmovq %rax, %xmm7
    ucomisd %xmm4, %xmm7
    jbe .Lno_update0
    movapd %xmm7, %xmm4
.Lno_update0:

    // extract lane 1
    vpextrq $1, %xmm6, %rax
    vmovq %rax, %xmm7
    ucomisd %xmm4, %xmm7
    jbe .Lno_update1
    movapd %xmm7, %xmm4
.Lno_update1:

    // extract lanes 2,3 from upper half
    vextractf128 $1, %ymm6, %xmm7

    vpextrq $0, %xmm7, %rax
    vmovq %rax, %xmm8
    ucomisd %xmm4, %xmm8
    jbe .Lno_update2
    movapd %xmm8, %xmm4
.Lno_update2:

    vpextrq $1, %xmm7, %rax
    vmovq %rax, %xmm8
    ucomisd %xmm4, %xmm8
    jbe .Lno_update3
    movapd %xmm8, %xmm4
.Lno_update3:

    // advance pointer by 4 cells (224 bytes)
    addq $224, %rdx
    jmp .Lvector_loop

.Lpost_vector:
    cmpq %r11, %rdx
    jae .Ldone

.Lscalar_tail:
.Lscalar_loop:
    // one cell
    movsd (%rdx), %xmm5         // rho
    movsd 8(%rdx), %xmm6        // u
    movsd 32(%rdx), %xmm7       // p
    movsd 40(%rdx), %xmm0       // gamma

    mulsd %xmm0, %xmm7          // gamma*p
    divsd %xmm5, %xmm7          // a^2
    sqrtsd %xmm7, %xmm7         // a

    movsd %xmm6, %xmm0
    andpd .L_absmask(%rip), %xmm0   // |u|
    addsd %xmm0, %xmm7          // s

    // lambda is still in xmm0? No, we overwrote it. Use r8.
    vmovq %r8, %xmm0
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

    vmovq %r9, %xmm0            // cfl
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
    .long 0xffffffff, 0x7fffffff, 0xffffffff, 0x7fffffff
    .long 0xffffffff, 0x7fffffff, 0xffffffff, 0x7fffffff
.L_dblmax:
    .double 1.7976931348623157e+308

    .text
    .size spark_cfldt, .-spark_cfldt
