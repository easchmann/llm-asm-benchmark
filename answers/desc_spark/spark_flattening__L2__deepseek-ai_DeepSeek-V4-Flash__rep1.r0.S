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

    // Constants we need
    vmovapd .Lconst_double1(%rip), %ymm14     // [0.85, 0.85, ...]
    vmovapd .Lconst_double2(%rip), %ymm15     // [0.75, 0.75, ...]
    vmovapd .Lconst_double3(%rip), %ymm13     // [0.25, 0.25, ...]
    vmovapd .Lconst_double4(%rip), %ymm12     // [1.0, 1.0, ...]
    vmovapd .Lconst_double5(%rip), %ymm11     // [1e-99, ...]
    vmovapd .Lconst_double6(%rip), %ymm10     // [0.1, 0.1, ...]  for 0.85-0.75 = 0.10
    vmovapd .Lconst_double7(%rip), %ymm9      // [0.5, 0.5, ...]  for 0.75-0.25 = 0.50
    vmovapd .Lconst_double8(%rip), %ymm8      // [0.0, 0.0, ...]

    // We need to compute for each i, using q[7*(i+3)+v] layout.
    // We'll access via base + 7*index*8 bytes.
    // Since 7 doesn't fit a power of two, we'll use scalar loads but vector ops for the math.

    // Loop over i from 0 to n-1, compute flat[i]
    xorq    %r15, %r15        // i = 0
    cmpq    %rdi, %r15
    jge     .Ldone

.Lloop:
    // For current i, compute f_{i-1}, f_i, f_{i+1}
    // We'll compute each f_j for j in {i-1, i, i+1}, then min.
    // For j = i-1: need q[7*(j+3)+...] etc.
    // We'll compute all three in one pass, but since indexing is scalar, we'll do scalar loads.

    // Helper macro to compute f_j given index j (store result in xmm0)
    // We'll compute for j = i-1, i, i+1 separately.
    // For each j, need p_{j-1}, p_j, p_{j+1}, p_{j+2}, p_{j-2} for pressures,
    // u_{j-1}, u_{j+1} for velocities, gamma_j.

    // Let's compute f for j = i-1 first.
    movq    %r15, %rax
    subq    $1, %rax          // j = i-1
    // Check bounds: j ranges from -3 to n+2? Actually we assume guard cells exist.
    // We compute indices safely: for j = i-1, we need cells j-2 .. j+2 -> i-3 .. i+1, all valid since q has guards.
    // So no need for boundary checks.

    // Compute for j = i-1
    // Load p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2}
    // q base + (7*(j+3)+0)*8 = density, 1 -> x-velocity, 2->y-vel, 3->z-vel, 4->pressure, 5->gamma, 6->energy
    // j = i-1 => j+3 = i+2 => index (i+2)*7 for cell base.
    // We'll compute address: rsi + (7*((i-1)+3)+field)*8 = rsi + (7*(i+2)+field)*8

    // Let's compute f_{i-1}
    movq    %r15, %rcx
    addq    $2, %rcx          // i+2
    imulq   $7, %rcx          // 7*(i+2)
    leaq    (%rsi,%rcx,8), %r8   // r8 = base for cell i+2 (j+3)

    // Load p_{j-2} = cell i ? j-2 = i-3 => cell index (i-3)+3 = i -> offset 7*i
    movq    %r15, %rcx
    imulq   $7, %rcx          // 7*i
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm0    // p_{j-2} (pressure field 4)

    // Load p_{j-1} = cell i-1 => (i-1)+3 = i+2? Wait: j-1 = i-2 => cell (i-2)+3 = i+1 => offset 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm1    // p_{j-1}

    // Load p_j = cell i => offset 7*i
    leaq    (%rsi,%r15,56), %r9  // 7*i*8 = 56*i
    vmovsd  32(%r9), %xmm2    // p_j

    // Load p_{j+1} = cell i+1 => offset 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm3    // p_{j+1}

    // Load p_{j+2} = cell i+2 => offset 7*(i+2)
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  32(%r9), %xmm4    // p_{j+2}

    // Compute Delta p_j = |p_{j+1} - p_{j-1}|
    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5  // absolute

    // b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    vsubsd  %xmm0, %xmm4, %xmm6
    vandpd  .Labs_mask(%rip), %xmm6, %xmm6  // abs
    // max(eta, abs)
    vmaxsd  %xmm11, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm7   // b_j

    // Z_j = Delta p_j / (gamma_j * p_j)
    // load gamma_j from cell i (offset 7*i + 5)
    leaq    (%rsi,%r15,56), %r9
    vmovsd  40(%r9), %xmm6   // gamma_j
    vmulsd  %xmm2, %xmm6, %xmm6  // gamma_j * p_j
    vdivsd  %xmm6, %xmm5, %xmm6  // Z_j

    // a_j = max(0, min(1, (0.85 - b_j) / (0.85-0.75)))
    vmovapd %xmm14, %xmm3   // 0.85
    vsubsd  %xmm7, %xmm3, %xmm3  // 0.85 - b_j
    vdivsd  %xmm10, %xmm3, %xmm3  // /0.10
    // min(1, ...)
    vminpd  .Lconst_double4(%rip), %xmm3, %xmm3  // min(1, ...)
    // max(0, ...)
    vmaxpd  .Lconst_double8(%rip), %xmm3, %xmm3  // a_j

    // Now check u_{j+1} < u_{j-1}? If so compute f_j else f_j=1
    // Load u_{j+1} = cell i+1, x-velocity field 1
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm4   // u_{j+1}

    // Load u_{j-1} = cell i-1
    movq    %r15, %rcx
    subq    $1, %rcx
    addq    $3, %rcx        // (i-1)+3 = i+2
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  8(%r9), %xmm5   // u_{j-1}

    // Compare u_{j+1} < u_{j-1}
    vucomisd %xmm5, %xmm4
    jae     .Lset_one_f_im1   // if u_{j+1} >= u_{j-1}, f_j = 1
    // else compute f_j = max(a_j, min(1, (0.75 - Z_j) / (0.75-0.25)))
    vmovapd %xmm15, %xmm7    // 0.75
    vsubsd  %xmm6, %xmm7, %xmm7  // 0.75 - Z_j
    vdivsd  %xmm9, %xmm7, %xmm7  // /0.50
    vminpd  .Lconst_double4(%rip), %xmm7, %xmm7  // min(1, ...)
    vmaxpd  %xmm3, %xmm7, %xmm7  // max(a_j, ...)
    vmovapd %xmm7, %xmm0  // f_{i-1}
    jmp     .Lhave_f_im1
.Lset_one_f_im1:
    vmovapd .Lconst_double4(%rip), %xmm0  // 1.0
.Lhave_f_im1:
    // Save f_{i-1} in xmm0

    // Now compute f_i for j = i
    // Use similar code but with j = i
    // We'll compute in xmm1 (result)

    // Load p_{i-2}, p_{i-1}, p_i, p_{i+1}, p_{i+2}
    // j = i => j+3 = i+3 => offset 7*(i+3)
    // We'll compute manually.

    // p_{i-2}: cell i-2 => (i-2)+3 = i+1 -> offset 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  32(%r8), %xmm0   // p_{i-2}

    // p_{i-1}: cell i-1 => offset 7*i
    leaq    (%rsi,%r15,56), %r8
    vmovsd  32(%r8), %xmm1   // p_{i-1}

    // p_i: cell i => offset 7*i
    vmovsd  32(%r8), %xmm2   // p_i (note: same as above but separate reg)

    // p_{i+1}: cell i+1 => offset 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  32(%r8), %xmm3

    // p_{i+2}: cell i+2 => offset 7*(i+2)
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  32(%r8), %xmm4

    // Delta p_i = |p_{i+1} - p_{i-1}|
    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5

    // b_i = Delta / max(eta, |p_{i+2} - p_{i-2}|)
    vsubsd  %xmm0, %xmm4, %xmm6
    vandpd  .Labs_mask(%rip), %xmm6, %xmm6
    vmaxsd  %xmm11, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm7

    // Z_i = Delta / (gamma_i * p_i)
    // gamma_i from cell i (offset 7*i + 5)
    leaq    (%rsi,%r15,56), %r8
    vmovsd  40(%r8), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm6

    // a_i = max(0, min(1, (0.85 - b_i)/0.10))
    vmovapd %xmm14, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vdivsd  %xmm10, %xmm3, %xmm3
    vminpd  .Lconst_double4(%rip), %xmm3, %xmm3
    vmaxpd  .Lconst_double8(%rip), %xmm3, %xmm3

    // Check u_{i+1} < u_{i-1}
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  8(%r8), %xmm4   // u_{i+1}
    movq    %r15, %rcx
    subq    $1, %rcx
    addq    $3, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  8(%r8), %xmm5   // u_{i-1}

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
    vmovapd .Lconst_double4(%rip), %xmm1  // 1.0
.Lhave_f_i:

    // Now compute f_{i+1} for j = i+1
    // j = i+1 => j+3 = i+4 => offset 7*(i+4)
    // p_{i-1}, p_i, p_{i+1}, p_{i+2}, p_{i+3} needed

    // p_{i-1}: cell i-1 => offset 7*i
    leaq    (%rsi,%r15,56), %r8
    vmovsd  32(%r8), %xmm0   // p_{i-1}

    // p_i: cell i => offset 7*i
    vmovsd  32(%r8), %xmm1   // p_i

    // p_{i+1}: cell i+1 => offset 7*(i+1)
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  32(%r8), %xmm2

    // p_{i+2}: cell i+2 => offset 7*(i+2)
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  32(%r8), %xmm3

    // p_{i+3}: cell i+3 => offset 7*(i+3)
    movq    %r15, %rcx
    addq    $3, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  32(%r8), %xmm4

    // Delta p_{i+1} = |p_{i+2} - p_i|
    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5

    // b = Delta / max(eta, |p_{i+3} - p_{i-1}|)
    vsubsd  %xmm0, %xmm4, %xmm6
    vandpd  .Labs_mask(%rip), %xmm6, %xmm6
    vmaxsd  %xmm11, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm7

    // Z = Delta / (gamma_{i+1} * p_{i+1})
    // gamma_{i+1} from cell i+1
    movq    %r15, %rcx
    addq    $1, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  40(%r8), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm6

    // a = max(0, min(1, (0.85 - b)/0.10))
    vmovapd %xmm14, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vdivsd  %xmm10, %xmm3, %xmm3
    vminpd  .Lconst_double4(%rip), %xmm3, %xmm3
    vmaxpd  .Lconst_double8(%rip), %xmm3, %xmm3

    // Check u_{i+2} < u_i
    movq    %r15, %rcx
    addq    $2, %rcx
    imulq   $7, %rcx
    leaq    (%rsi,%rcx,8), %r8
    vmovsd  8(%r8), %xmm4   // u_{i+2}
    leaq    (%rsi,%r15,56), %r8
    vmovsd  8(%r8), %xmm5   // u_i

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
    vmovapd .Lconst_double4(%rip), %xmm2  // 1.0
.Lhave_f_ip1:

    // Now flat[i] = min(f_{i-1}, f_i, f_{i+1})
    vminpd  %xmm1, %xmm0, %xmm0   // min(f_im1, f_i)
    vminpd  %xmm2, %xmm0, %xmm0   // min with f_ip1
    // Store to flat[i]
    leaq    (%rdx,%r15,8), %r8
    vmovsd  %xmm0, (%r8)

    // increment i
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
