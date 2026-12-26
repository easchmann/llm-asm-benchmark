    .text
    .globl spark_flattening
    .type spark_flattening, @function

// void spark_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          // align stack

    // Constants
    vmovapd .Lconst_double1(%rip), %ymm14     // [0.85, 0.85, ...]
    vmovapd .Lconst_double2(%rip), %ymm15     // [0.75, 0.75, ...]
    vmovapd .Lconst_double3(%rip), %ymm13     // [0.25, 0.25, ...]
    vmovapd .Lconst_double4(%rip), %ymm12     // [1.0, 1.0, ...]
    vmovapd .Lconst_double5(%rip), %ymm11     // [1e-99, ...]
    vmovapd .Lconst_double6(%rip), %ymm10     // [0.1, 0.1, ...]
    vmovapd .Lconst_double7(%rip), %ymm9      // [0.5, 0.5, ...]
    vmovapd .Lconst_double8(%rip), %ymm8      // [0.0, 0.0, ...]

    xorq    %r15, %r15        // i = 0
    cmpq    %rdi, %r15
    jge     .Ldone

.Lloop:
    // Compute f_{i-1} in xmm0
    // j = i-1, need cells i-1, i, i+1, i+2, i+3 (for j-2..j+2)
    movq    %r15, %rax
    subq    $1, %rax          // j = i-1

    // p_{j-2} = cell (j-2)+3 = i+1, offset = 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm0    // p_{j-2}

    // p_{j-1} = cell (j-1)+3 = i+2, offset = 7*(i+2)
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm1    // p_{j-1}

    // p_j = cell j+3 = i+2, offset = 7*(i+2)
    // Actually j = i-1, so j+3 = i+2, same as above
    vmovsd  32(%r9), %xmm2    // p_j

    // p_{j+1} = cell (j+1)+3 = i+3, offset = 7*(i+3)
    movq    %r15, %rcx
    addq    $3, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm3    // p_{j+1}

    // p_{j+2} = cell (j+2)+3 = i+4, offset = 7*(i+4)
    movq    %r15, %rcx
    addq    $4, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm4    // p_{j+2}

    // Compute Delta p_j = |p_{j+1} - p_{j-1}|
    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5

    // b_j = Delta / max(eta, |p_{j+2} - p_{j-2}|)
    vsubsd  %xmm0, %xmm4, %xmm6
    vandpd  .Labs_mask(%rip), %xmm6, %xmm6
    vmaxsd  %xmm11, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm7   // b_j

    // Z_j = Delta / (gamma_j * p_j)
    // gamma_j = cell i+2, offset = 7*(i+2)+5
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  40(%r9), %xmm6   // gamma_j
    vmulsd  %xmm2, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm6   // Z_j

    // a_j = max(0, min(1, (0.85 - b_j)/0.10))
    vmovapd %xmm14, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vdivsd  %xmm10, %xmm3, %xmm3
    vminpd  .Lconst_double4(%rip), %xmm3, %xmm3
    vmaxpd  .Lconst_double8(%rip), %xmm3, %xmm3

    // Check u_{j+1} < u_{j-1}
    // u_{j+1} = cell i+3, offset = 7*(i+3)+1
    movq    %r15, %rcx
    addq    $3, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm4    // u_{j+1}

    // u_{j-1} = cell i+1, offset = 7*(i+1)+1
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm5    // u_{j-1}

    vucomisd %xmm5, %xmm4
    jae     .Lset_one_f_im1
    vmovapd %xmm15, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vdivsd  %xmm9, %xmm7, %xmm7
    vminpd  .Lconst_double4(%rip), %xmm7, %xmm7
    vmaxpd  %xmm3, %xmm7, %xmm7
    vmovapd %xmm7, %xmm0
    jmp     .Lhave_f_im1
.Lset_one_f_im1:
    vmovapd .Lconst_double4(%rip), %xmm0
.Lhave_f_im1:

    // Compute f_i in xmm1
    // j = i, need cells i-1, i, i+1, i+2, i+3
    // p_{j-2} = cell i-2, offset = 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm0   // p_{j-2}

    // p_{j-1} = cell i-1, offset = 7*i
    movq    %r15, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm1   // p_{j-1}

    // p_j = cell i, offset = 7*i
    vmovsd  32(%r9), %xmm2   // p_j

    // p_{j+1} = cell i+1, offset = 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm3   // p_{j+1}

    // p_{j+2} = cell i+2, offset = 7*(i+2)
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm4   // p_{j+2}

    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5

    vsubsd  %xmm0, %xmm4, %xmm6
    vandpd  .Labs_mask(%rip), %xmm6, %xmm6
    vmaxsd  %xmm11, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm7

    // gamma_i = cell i, offset = 7*i+5
    movq    %r15, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  40(%r9), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm6

    vmovapd %xmm14, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vdivsd  %xmm10, %xmm3, %xmm3
    vminpd  .Lconst_double4(%rip), %xmm3, %xmm3
    vmaxpd  .Lconst_double8(%rip), %xmm3, %xmm3

    // Check u_{i+1} < u_{i-1}
    // u_{i+1} = cell i+1, offset = 7*(i+1)+1
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm4

    // u_{i-1} = cell i-1, offset = 7*i+1
    movq    %r15, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm5

    vucomisd %xmm5, %xmm4
    jae     .Lset_one_f_i
    vmovapd %xmm15, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vdivsd  %xmm9, %xmm7, %xmm7
    vminpd  .Lconst_double4(%rip), %xmm7, %xmm7
    vmaxpd  %xmm3, %xmm7, %xmm7
    vmovapd %xmm7, %xmm1
    jmp     .Lhave_f_i
.Lset_one_f_i:
    vmovapd .Lconst_double4(%rip), %xmm1
.Lhave_f_i:

    // Compute f_{i+1} in xmm2
    // j = i+1, need cells i-1, i, i+1, i+2, i+3
    // p_{j-2} = cell i-1, offset = 7*i
    movq    %r15, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm0   // p_{j-2}

    // p_{j-1} = cell i, offset = 7*i
    vmovsd  32(%r9), %xmm1   // p_{j-1}

    // p_j = cell i+1, offset = 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm2   // p_j

    // p_{j+1} = cell i+2, offset = 7*(i+2)
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm3   // p_{j+1}

    // p_{j+2} = cell i+3, offset = 7*(i+3)
    movq    %r15, %rcx
    addq    $3, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm4   // p_{j+2}

    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5

    vsubsd  %xmm0, %xmm4, %xmm6
    vandpd  .Labs_mask(%rip), %xmm6, %xmm6
    vmaxsd  %xmm11, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm7

    // gamma_{i+1} = cell i+1, offset = 7*(i+1)+5
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  40(%r9), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm6

    vmovapd %xmm14, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vdivsd  %xmm10, %xmm3, %xmm3
    vminpd  .Lconst_double4(%rip), %xmm3, %xmm3
    vmaxpd  .Lconst_double8(%rip), %xmm3, %xmm3

    // Check u_{i+2} < u_i
    // u_{i+2} = cell i+2, offset = 7*(i+2)+1
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm4

    // u_i = cell i, offset = 7*i+1
    movq    %r15, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm5

    vucomisd %xmm5, %xmm4
    jae     .Lset_one_f_ip1
    vmovapd %xmm15, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vdivsd  %xmm9, %xmm7, %xmm7
    vminpd  .Lconst_double4(%rip), %xmm7, %xmm7
    vmaxpd  %xmm3, %xmm7, %xmm7
    vmovapd %xmm7, %xmm2
    jmp     .Lhave_f_ip1
.Lset_one_f_ip1:
    vmovapd .Lconst_double4(%rip), %xmm2
.Lhave_f_ip1:

    // flat[i] = min(f_{i-1}, f_i, f_{i+1})
    vminpd  %xmm1, %xmm0, %xmm0
    vminpd  %xmm2, %xmm0, %xmm0
    leaq    (%rdx,%r15,8), %r8
    vmovsd  %xmm0, (%r8)

    incq    %r15
    cmpq    %rdi, %r15
    jl      .Lloop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lconst_double1:
    .double 0.85, 0.85, 0.85, 0.85
.Lconst_double2:
    .double 0.75, 0.75, 0.75, 0.75
.Lconst_double3:
    .double 0.25, 0.25, 0.25, 0.25
.Lconst_double4:
    .double 1.0, 1.0, 1.0, 1.0
.Lconst_double5:
    .double 1e-99, 1e-99, 1e-99, 1e-99
.Lconst_double6:
    .double 0.10, 0.10, 0.10, 0.10
.Lconst_double7:
    .double 0.50, 0.50, 0.50, 0.50
.Lconst_double8:
    .double 0.0, 0.0, 0.0, 0.0

    .size spark_flattening, .-spark_flattening
