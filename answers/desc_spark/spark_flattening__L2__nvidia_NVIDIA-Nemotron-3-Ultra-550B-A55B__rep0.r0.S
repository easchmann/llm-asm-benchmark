.section .rodata
.align 32
// Double constants
const_eta:     .double 1e-99, 1e-99, 1e-99, 1e-99
const_1:       .double 1.0, 1.0, 1.0, 1.0
const_0:       .double 0.0, 0.0, 0.0, 0.0
const_8p5:     .double 8.5, 8.5, 8.5, 8.5
const_10:      .double 10.0, 10.0, 10.0, 10.0
const_1p5:     .double 1.5, 1.5, 1.5, 1.5
const_2:       .double 2.0, 2.0, 2.0, 2.0
const_abs_mask:.quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff

// Integer constants (4 ints each)
const_7:       .long 7,7,7,7
const_11:      .long 11,11,11,11
const_18:      .long 18,18,18,18
const_25:      .long 25,25,25,25
const_32:      .long 32,32,32,32
const_39:      .long 39,39,39,39
const_15:      .long 15,15,15,15
const_29:      .long 29,29,29,29
const_26:      .long 26,26,26,26
const_4:       .long 4,4,4,4
init_jvec:     .long -1,0,1,2

.text
.globl spark_flattening
.type spark_flattening, @function

.macro COMPUTE_F_VEC
    // Input: j_vec in %xmm0, q in %rsi
    // Output: f_vec in %ymm0
    // Clobbers: %ymm0-%ymm5, %ymm14, %ymm15, %xmm1-%xmm5
    vpmulld  %xmm6, %xmm0, %xmm1                // base = 7 * j_vec

    // p_jm2: idx = base + 11
    vpaddd   %xmm7, %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm0

    // p_jm1: idx = base + 18
    vpaddd   %xmm8, %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm1

    // p_j: idx = base + 25
    vpaddd   %xmm9, %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm2

    // p_jp1: idx = base + 32
    vpaddd   %xmm10, %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm3

    // p_jp2: idx = base + 39
    vpaddd   %xmm11, %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm4

    // u_jm1: idx = base + 15
    vpaddd   %xmm12, %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm5

    // u_jp1: idx = base + 29
    vpaddd   %xmm13, %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm14

    // gamma_j: idx = base + 26 (load const_26 from memory)
    vpaddd   const_26(%rip), %xmm1, %xmm2
    vmovdqa  %xmm2, %ymm14
    vgatherdpd (%rsi, %ymm14, 8), %ymm15

    // denom_b = |p_jp2 - p_jm2|
    vsubpd   %ymm0, %ymm4, %ymm4
    vandpd   %ymm13, %ymm4, %ymm4
    vmaxpd   %ymm6, %ymm4, %ymm4

    // Delta_p = |p_jp1 - p_jm1|
    vsubpd   %ymm1, %ymm3, %ymm3
    vandpd   %ymm13, %ymm3, %ymm3

    // b = Delta_p / denom_b
    vdivpd   %ymm4, %ymm3, %ymm0

    // Z = Delta_p / (gamma_j * p_j)
    vmulpd   %ymm15, %ymm2, %ymm2
    vdivpd   %ymm2, %ymm3, %ymm3

    // a = clamp(8.5 - 10*b, 0, 1)
    vmulpd   %ymm10, %ymm0, %ymm0
    vsubpd   %ymm0, %ymm9, %ymm0
    vmaxpd   %ymm8, %ymm0, %ymm0
    vminpd   %ymm7, %ymm0, %ymm0

    // tmp = clamp(1.5 - 2*Z, 0, 1)
    vmulpd   %ymm12, %ymm3, %ymm3
    vsubpd   %ymm3, %ymm11, %ymm3
    vmaxpd   %ymm8, %ymm3, %ymm3
    vminpd   %ymm7, %ymm3, %ymm3

    // f_cond = max(a, tmp)
    vmaxpd   %ymm3, %ymm0, %ymm0

    // condition: u_jp1 < u_jm1
    vcmppd   $1, %ymm14, %ymm5, %ymm14

    // blend: if condition true use f_cond else 1.0
    vblendvpd %ymm14, %ymm7, %ymm0, %ymm0
.endm

.macro SCALAR_F
    // Input: j in %r11
    // Output: f in %xmm0
    // Clobbers: %xmm1-%xmm10, %rax
    // p_jm2
    leaq     -2(%r11), %rax
    imulq    $56, %rax
    addq     $200, %rax
    vmovsd   (%rsi, %rax), %xmm1
    // p_jm1
    leaq     -1(%r11), %rax
    imulq    $56, %rax
    addq     $200, %rax
    vmovsd   (%rsi, %rax), %xmm2
    // p_j
    leaq     0(%r11), %rax
    imulq    $56, %rax
    addq     $200, %rax
    vmovsd   (%rsi, %rax), %xmm3
    // p_jp1
    leaq     1(%r11), %rax
    imulq    $56, %rax
    addq     $200, %rax
    vmovsd   (%rsi, %rax), %xmm4
    // p_jp2
    leaq     2(%r11), %rax
    imulq    $56, %rax
    addq     $200, %rax
    vmovsd   (%rsi, %rax), %xmm5
    // u_jm1
    leaq     -1(%r11), %rax
    imulq    $56, %rax
    addq     $176, %rax
    vmovsd   (%rsi, %rax), %xmm6
    // u_jp1
    leaq     1(%r11), %rax
    imulq    $56, %rax
    addq     $176, %rax
    vmovsd   (%rsi, %rax), %xmm7
    // gamma_j
    leaq     0(%r11), %rax
    imulq    $56, %rax
    addq     $208, %rax
    vmovsd   (%rsi, %rax), %xmm8

    // Delta_p = |p_jp1 - p_jm1|
    vsubsd   %xmm2, %xmm4, %xmm9
    vandpd   const_abs_mask(%rip), %xmm9, %xmm9
    // denom_b = |p_jp2 - p_jm2|
    vsubsd   %xmm1, %xmm5, %xmm10
    vandpd   const_abs_mask(%rip), %xmm10, %xmm10
    vmaxsd   const_eta(%rip), %xmm10, %xmm10
    // b = Delta_p / denom_b
    vdivsd   %xmm10, %xmm9, %xmm4
    // Z = Delta_p / (gamma_j * p_j)
    vmulsd   %xmm8, %xmm3, %xmm3
    vdivsd   %xmm3, %xmm9, %xmm3
    // a = clamp(8.5 - 10*b, 0, 1)
    vmulsd   const_10(%rip), %xmm4, %xmm4
    vsubsd   %xmm4, const_8p5(%rip), %xmm4
    vmaxsd   const_0(%rip), %xmm4, %xmm4
    vminsd   const_1(%rip), %xmm4, %xmm4
    // tmp = clamp(1.5 - 2*Z, 0, 1)
    vmulsd   const_2(%rip), %xmm3, %xmm3
    vsubsd   %xmm3, const_1p5(%rip), %xmm3
    vmaxsd   const_0(%rip), %xmm3, %xmm3
    vminsd   const_1(%rip), %xmm3, %xmm3
    // f_cond = max(a, tmp)
    vmaxsd   %xmm3, %xmm4, %xmm4
    // condition: u_jp1 < u_jm1
    vcomisd  %xmm7, %xmm6
    jb       1f
    vmovsd   const_1(%rip), %xmm0
    jmp      2f
1:
    vmovsd   %xmm4, %xmm0
2:
.endm

spark_flattening:
    // Prologue
    pushq    %rbp
    movq     %rsp, %rbp
    subq     $360, %rsp                  // 320 for YMM6-15 + 40 for alignment/prev_f

    // Save callee-saved YMM registers (YMM6-15)
    vmovdqu  %ymm6, 0(%rsp)
    vmovdqu  %ymm7, 32(%rsp)
    vmovdqu  %ymm8, 64(%rsp)
    vmovdqu  %ymm9, 96(%rsp)
    vmovdqu  %ymm10, 128(%rsp)
    vmovdqu  %ymm11, 160(%rsp)
    vmovdqu  %ymm12, 192(%rsp)
    vmovdqu  %ymm13, 224(%rsp)
    vmovdqu  %ymm14, 256(%rsp)
    vmovdqu  %ymm15, 288(%rsp)

    // Load double constants into YMM6-13
    vmovupd  const_eta(%rip), %ymm6
    vmovupd  const_1(%rip), %ymm7
    vmovupd  const_0(%rip), %ymm8
    vmovupd  const_8p5(%rip), %ymm9
    vmovupd  const_10(%rip), %ymm10
    vmovupd  const_1p5(%rip), %ymm11
    vmovupd  const_2(%rip), %ymm12
    vmovupd  const_abs_mask(%rip), %ymm13

    // Load integer constants into XMM6-13
    vmovdqa  const_7(%rip), %xmm6
    vmovdqa  const_11(%rip), %xmm7
    vmovdqa  const_18(%rip), %xmm8
    vmovdqa  const_25(%rip), %xmm9
    vmovdqa  const_32(%rip), %xmm10
    vmovdqa  const_39(%rip), %xmm11
    vmovdqa  const_15(%rip), %xmm12
    vmovdqa  const_29(%rip), %xmm13

    // Compute n_f = n + 2
    movq     %rdi, %rcx
    addq     $2, %rcx                    // %rcx = n_f

    // If n_f < 4, handle with scalar code
    cmpq     $4, %rcx
    jl       scalar_all

    // n_vec = n_f / 4, rem = n_f % 4
    movq     %rcx, %r8
    shrq     $2, %r8                     // %r8 = n_vec
    movq     %rcx, %r9
    andq     $3, %r9                     // %r9 = rem

    // Initialize loop variables
    vmovdqa  init_jvec(%rip), %xmm0      // j_vec = [-1,0,1,2]
    xorq     %r10, %r10                  // i = 0 (flat index)
    movq     $-1, %r11                   // current j = -1

    // ----- First vector iteration -----
    COMPUTE_F_VEC                        // f_vec in %ymm0

    // Compute flat[0] and flat[1]
    vextractf128 $0, %ymm0, %xmm1        // %xmm1 = [f_{-1}, f_0]
    vextractf128 $1, %ymm0, %xmm2        // %xmm2 = [f_1, f_2]

    // flat[0] = min(f_{-1}, f_0, f_1)
    vmovapd  %xmm1, %xmm3
    vpermilpd $1, %xmm3, %xmm3
    vminpd   %xmm1, %xmm3, %xmm3
    vmovsd   %xmm2, %xmm4
    vminpd   %xmm4, %xmm3, %xmm3
    vmovsd   %xmm3, (%rdx)               // store flat[0]

    // flat[1] = min(f_0, f_1, f_2)
    vmovapd  %xmm1, %xmm3
    vpermilpd $1, %xmm3, %xmm3
    vmovsd   %xmm2, %xmm4
    vminpd   %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm2, %xmm4
    vminpd   %xmm4, %xmm3, %xmm3
    vmovsd   %xmm3, 8(%rdx)              // store flat[1]

    // prev_f = [f_1, f_2]
    vmovapd  %xmm2, -16(%rbp)

    // Update loop variables
    movq     $2, %r10                    // i = 2
    movq     $3, %r11                    // j = 3
    vpaddd   const_4(%rip), %xmm0, %xmm0 // j_vec += 4
    decq     %r8                         // one vector iteration done
    jz       check_remainder

// ----- Main vector loop -----
main_vector_loop:
    COMPUTE_F_VEC                        // f_vec in %ymm0

    // Extract f0..f3
    vextractf128 $0, %ymm0, %xmm1        // %xmm1 = [f0, f1]
    vextractf128 $1, %ymm0, %xmm2        // %xmm2 = [f2, f3]

    // Load prev_f = [prev0, prev1]
    vmovapd  -16(%rbp), %xmm3

    // flat[i]   = min(prev0, prev1, f0)
    vmovapd  %xmm3, %xmm4
    vpermilpd $1, %xmm4, %xmm4
    vminpd   %xmm3, %xmm4, %xmm4
    vmovsd   %xmm1, %xmm5
    vminpd   %xmm5, %xmm4, %xmm4
    vmovsd   %xmm4, (%rdx, %r10, 8)

    // flat[i+1] = min(prev1, f0, f1)
    vmovapd  %xmm3, %xmm4
    vpermilpd $1, %xmm4, %xmm4
    vmovsd   %xmm1, %xmm5
    vminpd   %xmm5, %xmm4, %xmm4
    vpermilpd $1, %xmm1, %xmm5
    vminpd   %xmm5, %xmm4, %xmm4
    vmovsd   %xmm4, 8(%rdx, %r10, 8)

    // flat[i+2] = min(f0, f1, f2)
    vmovsd   %xmm1, %xmm4
    vpermilpd $1, %xmm1, %xmm5
    vminpd   %xmm5, %xmm4, %xmm4
    vmovsd   %xmm2, %xmm5
    vminpd   %xmm5, %xmm4, %xmm4
    vmovsd   %xmm4, 16(%rdx, %r10, 8)

    // flat[i+3] = min(f1, f2, f3)
    vmovsd   %xmm1, %xmm4
    vpermilpd $1, %xmm1, %xmm4
    vmovsd   %xmm2, %xmm5
    vminpd   %xmm5, %xmm4, %xmm4
    vpermilpd $1, %xmm2, %xmm5
    vminpd   %xmm5, %xmm4, %xmm4
    vmovsd   %xmm4, 24(%rdx, %r10, 8)

    // Update prev_f = [f2, f3]
    vmovapd  %xmm2, -16(%rbp)

    // Update loop variables
    addq     $4, %r10                    // i += 4
    addq     $4, %r11                    // j += 4
    vpaddd   const_4(%rip), %xmm0, %xmm0 // j_vec += 4
    decq     %r8
    jnz      main_vector_loop

check_remainder:
    // ----- Remainder scalar loop -----
    testq    %r9, %r9
    jz       exit_function

remainder_loop:
    SCALAR_F                             // f in %xmm0

    // Load prev_f = [prev0, prev1]
    vmovapd  -16(%rbp), %xmm1

    // flat[i] = min(prev0, prev1, f)
    vmovapd  %xmm1, %xmm2
    vpermilpd $1, %xmm2, %xmm2
    vminpd   %xmm1, %xmm2, %xmm2
    vminpd   %xmm0, %xmm2, %xmm2
    vmovsd   %xmm2, (%rdx, %r10, 8)

    // Update prev_f = [prev1, f]
    vpermilpd $1, %xmm1, %xmm1
    vmovhlps %xmm0, %xmm1, %xmm1
    vmovapd  %xmm1, -16(%rbp)

    incq     %r10
    incq     %r11
    decq     %r9
    jnz      remainder_loop

    jmp      exit_function

// ----- Scalar fallback for n_f < 4 (i.e., n=1) -----
scalar_all:
    // n_f = 3 (since n>=1, n_f < 4 => n=1, n_f=3)
    movq     $-1, %r11                   // j = -1

    // f_{-1}
    SCALAR_F
    vmovsd   %xmm0, -32(%rbp)

    // f_0
    incq     %r11
    SCALAR_F
    vmovsd   %xmm0, -24(%rbp)

    // f_1
    incq     %r11
    SCALAR_F
    vmovsd   %xmm0, -16(%rbp)

    // flat[0] = min(f_{-1}, f_0, f_1)
    vmovsd   -32(%rbp), %xmm0
    vminsd   -24(%rbp), %xmm0, %xmm0
    vminsd   -16(%rbp), %xmm0, %xmm0
    vmovsd   %xmm0, (%rdx)

exit_function:
    // Restore callee-saved YMM registers
    vmovdqu  0(%rsp), %ymm6
    vmovdqu  32(%rsp), %ymm7
    vmovdqu  64(%rsp), %ymm8
    vmovdqu  96(%rsp), %ymm9
    vmovdqu  128(%rsp), %ymm10
    vmovdqu  160(%rsp), %ymm11
    vmovdqu  192(%rsp), %ymm12
    vmovdqu  224(%rsp), %ymm13
    vmovdqu  256(%rsp), %ymm14
    vmovdqu  288(%rsp), %ymm15

    leave
    ret

.size spark_flattening, .-spark_flattening
