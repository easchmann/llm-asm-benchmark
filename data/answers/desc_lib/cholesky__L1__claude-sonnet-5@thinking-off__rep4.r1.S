// long cholesky(long n, double *A)
//
// rdi = n, rsi = A
//
// for j in 0..n-1:
//   d = A[j*n+j] - sum_{k=0}^{j-1} A[j*n+k]^2
//   if not (d>0) return j+1
//   A[j*n+j] = sqrt(d)
//   for i in j+1..n-1:
//     A[i*n+j] = (A[i*n+j] - sum_{k=0}^{j-1} A[i*n+k]*A[j*n+k]) / A[j*n+j]
// return 0

.text
.globl cholesky
.type cholesky,@function
cholesky:
    // rdi = n, rsi = A
    testq   %rdi, %rdi
    jle     .Lret0

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      // n
    movq    %rsi, %r14      // A base

    xorq    %r12, %r12      // j = 0

.Lcol_loop:
    cmpq    %r15, %r12
    jge     .Ldone

    // rowj = A + j*n*8
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r13   // r13 = &A[j*n]  (row j base)

    // compute d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
    vxorpd  %xmm0, %xmm0, %xmm0   // accumulator (scalar sums, low lane)
    xorq    %rcx, %rcx            // k = 0

    // vector accumulation using ymm
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %r12, %rdx             // j count
    cmpq    $4, %rdx
    jl      .Lskip_vec_d

.Lvec_d_loop:
    cmpq    $4, %rdx
    jl      .Lvec_d_done
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    subq    $4, %rdx
    jmp     .Lvec_d_loop

.Lvec_d_done:
    // horizontal sum ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm0, %xmm0

.Lskip_vec_d:
    // scalar tail for remaining k's (rcx..j-1)
.Lscalar_d_loop:
    cmpq    %r12, %rcx
    jge     .Ld_scalar_done
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_d_loop

.Ld_scalar_done:
    // d = A[j][j] - sum
    vmovsd  (%r13,%r12,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1   // xmm1 = d

    vxorpd  %xmm4, %xmm4, %xmm4
    vcomisd %xmm4, %xmm1
    jbe     .Lfail

    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r12,8)   // A[j][j] = sqrt(d)

    // now loop over rows i = j+1 .. n-1
    movq    %r12, %r8
    incq    %r8                     // i = j+1

.Lrow_loop:
    cmpq    %r15, %r8
    jge     .Lrow_done

    movq    %r8, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r9      // row i base

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx

    vxorpd  %ymm5, %ymm5, %ymm5
    movq    %r12, %rdx
    cmpq    $4, %rdx
    jl      .Lskip_vec_s

.Lvec_s_loop:
    cmpq    $4, %rdx
    jl      .Lvec_s_done
    vmovupd (%r9,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    addq    $4, %rcx
    subq    $4, %rdx
    jmp     .Lvec_s_loop

.Lvec_s_done:
    vextractf128 $1, %ymm5, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, %xmm0, %xmm0

.Lskip_vec_s:
.Lscalar_s_loop:
    cmpq    %r12, %rcx
    jge     .Ls_scalar_done
    vmovsd  (%r9,%rcx,8), %xmm2
    vmovsd  (%r13,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_s_loop

.Ls_scalar_done:
    vmovsd  (%r9,%r12,8), %xmm2     // A[i][j]
    vsubsd  %xmm0, %xmm2, %xmm2     // A[i][j] - sum
    vdivsd  %xmm1, %xmm2, %xmm2     // divide by A[j][j] (sqrt(d)) kept in xmm1
    vmovsd  %xmm2, (%r9,%r12,8)

    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    incq    %r12
    jmp     .Lcol_loop

.Lfail:
    movq    %r12, %rax
    incq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Ldone:
    xorq    %rax, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lret0:
    xorq    %rax, %rax
    ret

.size cholesky,.-cholesky
