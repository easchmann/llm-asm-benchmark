// gemm.S
// void gemm(long ni, long nj, long nk, double alpha, double beta,
//           double *C, const double *A, const double *B)
// C = alpha * A * B + beta * C
// Row-major. ni, nj, nk >= 1.

// Regs: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

.globl gemm
.text
.p2align 4
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        // r15 = ni
    movq    %rsi, %r14        // r14 = nj
    movq    %rdx, %r13        // r13 = nk
    movq    %rcx, %rbx        // rbx = C
    movq    %r8,  %rbp        // rbp = A
    movq    %r9,  %r12        // r12 = B

    // Broadcast scalars to 128-bit (2 doubles) for the "vector" path
    // and keep the scalar copies in xmm10/xmm11
    vbroadcastsd %xmm0, %xmm8     // xmm8  = [alpha, alpha]
    vbroadcastsd %xmm1, %xmm9     // xmm9  = [beta,  beta ]
    movsd        %xmm0, %xmm10    // xmm10 = [alpha, 0   ]
    movsd        %xmm1, %xmm11    // xmm11 = [beta,  0   ]

    // Test beta == 0
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    je      .Lbeta_zero

// ================= beta != 0 =================
.Lbeta_nonzero:
    xorq    %rdi, %rdi        // i = 0

.Li_loop_nz:
    cmpq    %r15, %rdi
    jge     .Li_done

    xorq    %rsi, %rsi        // j = 0

.Lj_loop_nz:
    cmpq    %r14, %rsi
    jge     .Li_inc_nz

    movq    %r14, %rax
    subq    %rsi, %rax
    cmpq    $2, %rax
    jl      .Lnz_scalar

    // Vector path: 2 elements of j at a time
    xorpd   %xmm6, %xmm6      // acc = 0

    movq    %rdi, %r8
    imulq   %r13, %r8
    shlq    $3, %r8
    addq    %rbp, %r8         // r8 = &A[i][0]

    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r12, %r9         // r9 = &B[0][j]

    xorq    %rcx, %rcx

.Lk_loop_nz_v2:
    cmpq    %r13, %rcx
    jge     .Lnz_v2_done

    vbroadcastsd (%r8), %xmm1
    movupd  (%r9), %xmm3
    mulpd   %xmm3, %xmm1
    addpd   %xmm1, %xmm6

    addq    $8, %r8
    leaq    (%r9, %r14, 8), %r9
    incq    %rcx
    jmp     .Lnz_v2_loop

Lnz_v2_done:
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax        // rax = &C[i][j]

    mulpd   %xmm8, %xmm6      // alpha * acc

    movupd  (%rax), %xmm4     // C[i][j..j+1]
    mulpd   %xmm9, %xmm4      // beta * C
    addpd   %xmm6, %xmm4
    movupd  %xmm4, (%rax)

    addq    $2, %rsi
    jmp     .Lj_loop_nz

.Lnz_scalar:
    cmpq    %r14, %rsi
    jge     .Li_inc_nz

    xorpd   %xmm6, %xmm6      // acc = 0

    movq    %rdi, %r8
    imulq   %r13, %r8
    shlq    $3, %r8
    addq    %rbp, %r8
    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r12, %r9

    xorq    %rcx, %rcx

.Lk_loop_nz_s:
    cmpq    %r13, %rcx
    jge     .Lnz_s_done

    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm6

    addq    $8, %r8
    leaq    (%r9, %r14, 8), %r9
    incq    %rcx
    jmp     .Lk_loop_nz_s

.Lnz_s_done:
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    mulsd   %xmm10, %xmm6     // alpha * acc

    movsd   (%rax), %xmm4
    mulsd   %xmm11, %xmm4     // beta * C
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rax)

    incq    %rsi
    jmp     .Lj_loop_nz

.Li_inc_nz:
    incq    %rdi
    jmp     .Li_loop_nz

// ================= beta == 0 =================
.Lbeta_zero:
    xorq    %rdi, %rdi        // i = 0

.Li_loop_z:
    cmpq    %r15, %rdi
    jge     .Li_done

    xorq    %rsi, %rsi        // j = 0

.Lj_loop_z:
    cmpq    %r14, %rsi
    jge     .Li_inc_z

    movq    %r14, %rax
    subq    %rsi, %rax
    cmpq    $2, %rax
    jl      .Lz_scalar

    xorpd   %xmm6, %xmm6      // acc = 0

    movq    %rdi, %r8
    imulq   %r13, %r8
    shlq    $3, %r8
    addq    %rbp, %r8

    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r12, %r9

    xorq    %rcx, %rcx

.Lk_loop_z_v2:
    cmpq    %r13, %rcx
    jge     .Lz_v2_done

    vbroadcastsd (%r8), %xmm1
    movupd  (%r9), %xmm3
    mulpd   %xmm3, %xmm1
    addpd   %xmm1, %xmm6

    addq    $8, %r8
    leaq    (%r9, %r14, 8), %r9
    incq    %rcx
    jmp     .Lk_loop_z_v2

.Lz_v2_done:
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    mulpd   %xmm8, %xmm6      // alpha * acc
    movupd  %xmm6, (%rax)

    addq    $2, %rsi
    jmp     .Lj_loop_z

.Lz_scalar:
    cmpq    %r14, %rsi
    jge     .Li_inc_z

    xorpd   %xmm6, %xmm6

    movq    %rdi, %r8
    imulq   %r13, %r8
    shlq    $3, %r8
    addq    %rbp, %r8

    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r12, %r9

    xorq    %rcx, %rcx

.Lk_loop_z_s:
    cmpq    %r13, %rcx
    jge     .Lz_s_done

    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm6

    addq    $8, %r8
    leaq    (%r9, %r14, 8), %r9
    incq    %rcx
    jmp     .Lk_loop_z_s

.Lz_s_done:
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    mulsd   %xmm8, %xmm6      // alpha * acc  (only low lane matters)

    movsd   %xmm6, (%rax)

    incq    %rsi
    jmp     .Lj_loop_z

.Li_inc_z:
    incq    %rdi
    jmp     .Li_loop_z

.Li_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
