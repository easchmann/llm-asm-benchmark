    .text
    .globl spark_flattening
    .type spark_flattening, @function

// void spark_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat
// q: 7 doubles per cell, cell c at q[7*(c+3)+field]
// fields: 0=density, 1=x-vel, 2=y-vel, 3=z-vel, 4=pressure, 5=gamma, 6=energy

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          // align stack to 16 bytes

    xorq    %r15, %r15        // i = 0

.Lmain_loop:
    // === Compute f_{i-1} for j = i-1 ===
    // j-2 = i-3, j-1 = i-2, j = i-1, j+1 = i, j+2 = i+1
    // q indices: i, i+1, i+2, i+3, i+4
    
    // Load p_{j-2} = p(i-3) from q[i]
    movq    %r15, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm0    // p(i-3)
    
    // p_{j-1} = p(i-2) from q[i+1]
    movq    %r15, %rax
    addq    $1, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm1    // p(i-2)
    
    // p_j = p(i-1) from q[i+2]
    movq    %r15, %rax
    addq    $2, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm2    // p(i-1)
    
    // gamma_j for j=i-1 from q[i+2]
    movq    %r15, %rax
    addq    $2, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   40(%rcx), %xmm6    // gamma(i-1)
    
    // p_{j+1} = p(i) from q[i+3]
    movq    %r15, %rax
    addq    $3, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm3    // p(i)
    
    // p_{j+2} = p(i+1) from q[i+4]
    movq    %r15, %rax
    addq    $4, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm5    // p(i+1)
    
    // u_{j-1} = u(i-2) from q[i+1]
    movq    %r15, %rax
    addq    $1, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   8(%rcx), %xmm7     // u(i-2)
    
    // u_{j+1} = u(i) from q[i+3]
    movq    %r15, %rax
    addq    $3, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   8(%rcx), %xmm4     // u(i)
    
    // Delta = |p_{j+1} - p_{j-1}| = |p(i) - p(i-2)|
    movapd  %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    andpd   .Labs_mask(%rip), %xmm8
    
    // b = Delta / max(eta, |p_{j+2} - p_{j-2}|) = |p(i+1) - p(i-3)|
    movapd  %xmm5, %xmm9
    subsd   %xmm0, %xmm9
    andpd   .Labs_mask(%rip), %xmm9
    movsd   .Lc_1e99(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    movapd  %xmm8, %xmm10
    divsd   %xmm9, %xmm10    // b
    
    // Z = Delta / (gamma * p_j)
    movapd  %xmm6, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm8, %xmm11
    divsd   %xmm9, %xmm11    // Z
    
    // a = max(0, min(1, (0.85 - b)/0.10))
    movsd   .Lc_085(%rip), %xmm9
    subsd   %xmm10, %xmm9
    movsd   .Lc_010(%rip), %xmm13
    divsd   %xmm13, %xmm9
    movsd   .Lc_100(%rip), %xmm12
    minpd   %xmm12, %xmm9
    movsd   .Lc_000(%rip), %xmm14
    maxpd   %xmm14, %xmm9    // a
    
    // Check u_{j+1} < u_{j-1}: u(i) < u(i-2)?
    comisd  %xmm7, %xmm4
    jae     .Lf_im1_one
    // f = max(a, min(1, (0.75 - Z)/0.50))
    movsd   .Lc_075(%rip), %xmm7
    subsd   %xmm11, %xmm7
    movsd   .Lc_050(%rip), %xmm13
    divsd   %xmm13, %xmm7
    minpd   %xmm12, %xmm7
    maxpd   %xmm9, %xmm7
    movapd  %xmm7, %xmm0
    jmp     .Lf_im1_done
.Lf_im1_one:
    movapd  %xmm12, %xmm0
.Lf_im1_done:
    // f_{i-1} is in xmm0

    // === Compute f_i for j = i ===
    // j-2 = i-2, j-1 = i-1, j = i, j+1 = i+1, j+2 = i+2
    // q indices: i+1, i+2, i+3, i+4, i+5
    
    // p_{j-2} = p(i-2) from q[i+1]
    movq    %r15, %rax
    addq    $1, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm1    // p(i-2)
    
    // u_{j-1} = u(i-1) from q[i+2]
    movq    %r15, %rax
    addq    $2, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   8(%rcx), %xmm7     // u(i-1)
    
    // p_{j-1} = p(i-1) from q[i+2]
    movq    %r15, %rax
    addq    $2, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm2    // p(i-1)
    
    // p_j = p(i) from q[i+3]
    movq    %r15, %rax
    addq    $3, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm3    // p(i)
    
    // gamma_j for j=i from q[i+3]
    movq    %r15, %rax
    addq    $3, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   40(%rcx), %xmm6    // gamma(i)
    
    // u_j = u(i) from q[i+3]
    movq    %r15, %rax
    addq    $3, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   8(%rcx), %xmm4     // u(i)
    
    // p_{j+1} = p(i+1) from q[i+4]
    movq    %r15, %rax
    addq    $4, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm5    // p(i+1)
    
    // p_{j+2} = p(i+2) from q[i+5]
    movq    %r15, %rax
    addq    $5, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm0    // p(i+2)
    
    // Delta = |p_{j+1} - p_{j-1}| = |p(i+1) - p(i-1)|
    movapd  %xmm5, %xmm8
    subsd   %xmm2, %xmm8
    andpd   .Labs_mask(%rip), %xmm8
    
    // b = Delta / max(eta, |p_{j+2} - p_{j-2}|) = |p(i+2) - p(i-2)|
    movapd  %xmm0, %xmm9
    subsd   %xmm1, %xmm9
    andpd   .Labs_mask(%rip), %xmm9
    movsd   .Lc_1e99(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    movapd  %xmm8, %xmm10
    divsd   %xmm9, %xmm10    // b
    
    // Z = Delta / (gamma * p)
    movapd  %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    movapd  %xmm8, %xmm11
    divsd   %xmm9, %xmm11    // Z
    
    // a
    movsd   .Lc_085(%rip), %xmm9
    subsd   %xmm10, %xmm9
    movsd   .Lc_010(%rip), %xmm13
    divsd   %xmm13, %xmm9
    movsd   .Lc_100(%rip), %xmm12
    minpd   %xmm12, %xmm9
    movsd   .Lc_000(%rip), %xmm14
    maxpd   %xmm14, %xmm9    // a
    
    // Check u_{j+1} < u_{j-1}: u(i+1) < u(i-1)?
    // u(i+1) from q[i+4]
    movq    %r15, %rax
    addq    $4, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   8(%rcx), %xmm4     // u(i+1)
    
    comisd  %xmm7, %xmm4
    jae     .Lf_i_one
    // f = max(a, min(1, (0.75 - Z)/0.50))
    movsd   .Lc_075(%rip), %xmm7
    subsd   %xmm11, %xmm7
    movsd   .Lc_050(%rip), %xmm13
    divsd   %xmm13, %xmm7
    minpd   %xmm12, %xmm7
    maxpd   %xmm9, %xmm7
    movapd  %xmm7, %xmm1
    jmp     .Lf_i_done
.Lf_i_one:
    movapd  %xmm12, %xmm1
.Lf_i_done:
    // f_i is in xmm1

    // === Compute f_{i+1} for j = i+1 ===
    // j-2 = i-1, j-1 = i, j = i+1, j+1 = i+2, j+2 = i+3
    // q indices: i+2, i+3, i+4, i+5, i+6
    
    // p_{j-2} = p(i-1) from q[i+2]
    movq    %r15, %rax
    addq    $2, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm1    // p(i-1)
    
    // u_{j-1} = u(i) from q[i+3]
    movq    %r15, %rax
    addq    $3, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   8(%rcx), %xmm7     // u(i)
    
    // p_{j-1} = p(i) from q[i+3]
    movq    %r15, %rax
    addq    $3, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm2    // p(i)
    
    // p_j = p(i+1) from q[i+4]
    movq    %r15, %rax
    addq    $4, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm3    // p(i+1)
    
    // gamma_j for j=i+1 from q[i+4]
    movq    %r15, %rax
    addq    $4, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   40(%rcx), %xmm6    // gamma(i+1)
    
    // u_{j+1} = u(i+2) from q[i+5]
    movq    %r15, %rax
    addq    $5, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   8(%rcx), %xmm4     // u(i+2)
    
    // p_{j+1} = p(i+2) from q[i+5]
    movq    %r15, %rax
    addq    $5, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm5    // p(i+2)
    
    // p_{j+2} = p(i+3) from q[i+6]
    movq    %r15, %rax
    addq    $6, %rax
    imulq   $56, %rax
    leaq    (%rsi,%rax), %rcx
    movsd   32(%rcx), %xmm0    // p(i+3)
    
    // Delta = |p_{j+1} - p_{j-1}| = |p(i+2) - p(i)|
    movapd  %xmm5, %xmm8
    subsd   %xmm2, %xmm8
    andpd   .Labs_mask(%rip), %xmm8
    
    // b = Delta / max(eta, |p_{j+2} - p_{j-2}|) = |p(i+3) - p(i-1)|
    movapd  %xmm0, %xmm9
    subsd   %xmm1, %xmm9
    andpd   .Labs_mask(%rip), %xmm9
    movsd   .Lc_1e99(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    movapd  %xmm8, %xmm10
    divsd   %xmm9, %xmm10    // b
    
    // Z = Delta / (gamma * p)
    movapd  %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    movapd  %xmm8, %xmm11
    divsd   %xmm9, %xmm11    // Z
    
    // a
    movsd   .Lc_085(%rip), %xmm9
    subsd   %xmm10, %xmm9
    movsd   .Lc_010(%rip), %xmm13
    divsd   %xmm13, %xmm9
    movsd   .Lc_100(%rip), %xmm12
    minpd   %xmm12, %xmm9
    movsd   .Lc_000(%rip), %xmm14
    maxpd   %xmm14, %xmm9    // a
    
    // Check u_{j+1} < u_{j-1}: u(i+2) < u(i)?
    comisd  %xmm7, %xmm4
    jae     .Lf_ip1_one
    // f = max(a, min(1, (0.75 - Z)/0.50))
    movsd   .Lc_075(%rip), %xmm7
    subsd   %xmm11, %xmm7
    movsd   .Lc_050(%rip), %xmm13
    divsd   %xmm13, %xmm7
    minpd   %xmm12, %xmm7
    maxpd   %xmm9, %xmm7
    movapd  %xmm7, %xmm2
    jmp     .Lf_ip1_done
.Lf_ip1_one:
    movapd  %xmm12, %xmm2
.Lf_ip1_done:
    // f_{i+1} is in xmm2

    // flat[i] = min(f_{i-1}, f_i, f_{i+1})
    minpd   %xmm1, %xmm0    // min(f_{i-1}, f_i) in xmm0
    minpd   %xmm2, %xmm0    // min(that, f_{i+1})
    leaq    (%rdx,%r15,8), %rax
    movsd   %xmm0, (%rax)

    incq    %r15
    cmpq    %rdi, %r15
    jl      .Lmain_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lc_085:
    .double 0.85
.Lc_075:
    .double 0.75
.Lc_010:
    .double 0.10
.Lc_050:
    .double 0.50
.Lc_100:
    .double 1.0
.Lc_000:
    .double 0.0
.Lc_1e99:
    .double 1e-99
