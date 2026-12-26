.section .text
.globl atax
.type atax, @function
atax:
    .cfi_startproc
    // Save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    // rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    movq    %rdi, %r12          // m
    movq    %rsi, %r13          // n
    movq    %rdx, %r14          // A
    movq    %rcx, %r15          // x
    movq    %r8,  %rbx          // y
    movq    %r9,  %rbp          // tmp

    // ------------------------------------------------------------------
    // Zero y[0..n-1]
    // ------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0         // zero vector
    movq    %r13, %rax
    shrq    $2, %rax                    // rax = n/4
    xorq    %rcx, %rcx                  // index = 0
    testq   %rax, %rax
    jz      .L_zero_y_rem
.L_zero_y_vec:
    vmovupd %ymm0, (%rbx, %rcx, 8)
    addq    $4, %rcx
    decq    %rax
    jnz     .L_zero_y_vec
.L_zero_y_rem:
    movq    %r13, %rax
    andq    $3, %rax                    // rax = n%4
    testq   %rax, %rax
    jz      .L_zero_y_done
.L_zero_y_scalar:
    vmovq   %xmm0, (%rbx, %rcx, 8)      // store scalar zero
    incq    %rcx
    decq    %rax
    jnz     .L_zero_y_scalar
.L_zero_y_done:

    // ------------------------------------------------------------------
    // Outer loop over i = 0 .. m-1
    // ------------------------------------------------------------------
    xorq    %rdi, %rdi                  // i = 0
    jmp     .L_outer_cond

.L_outer_loop:
    // row_base = A + i * n * 8
    movq    %rdi, %rax
    imulq   %r13, %rax                  // rax = i * n
    leaq    (%r14, %rax, 8), %rsi       // rsi = &A[i*n]

    // --------------------------------------------------------------
    // Compute tmp[i] = dot(row_i, x)
    // --------------------------------------------------------------
    vxorpd  %ymm1, %ymm1, %ymm1         // vector accumulator
    movq    %r13, %rax
    shrq    $2, %rax                    // rax = n/4
    xorq    %rcx, %rcx                  // j = 0
    testq   %rax, %rax
    jz      .L_dot_rem
.L_dot_vec:
    vmovupd (%rsi, %rcx, 8), %ymm2      // load A[i, j:j+3]
    vmovupd (%r15, %rcx, 8), %ymm3      // load x[j:j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm1     // acc += A * x
    addq    $4, %rcx
    decq    %rax
    jnz     .L_dot_vec

.L_dot_rem:
    // Horizontal sum of ymm1 -> xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1         // xmm1[0] = sum of 4 lanes

    movq    %r13, %rax
    andq    $3, %rax                    // rax = n%4
    testq   %rax, %rax
    jz      .L_dot_done
.L_dot_scalar:
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmovsd  (%r15, %rcx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    decq    %rax
    jnz     .L_dot_scalar

.L_dot_done:
    vmovsd  %xmm1, (%rbp, %rdi, 8)      // tmp[i] = dot

    // --------------------------------------------------------------
    // Update y: y += tmp[i] * row_i
    // --------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm1           // broadcast tmp[i]
    movq    %r13, %rax
    shrq    $2, %rax                    // rax = n/4
    xorq    %rcx, %rcx                  // j = 0
    testq   %rax, %rax
    jz      .L_upd_rem
.L_upd_vec:
    vmovupd (%rsi, %rcx, 8), %ymm2      // load A[i, j:j+3]
    vmovupd (%rbx, %rcx, 8), %ymm3      // load y[j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3     // y += tmp[i] * A
    vmovupd %ymm3, (%rbx, %rcx, 8)      // store y
    addq    $4, %rcx
    decq    %rax
    jnz     .L_upd_vec

.L_upd_rem:
    movq    %r13, %rax
    andq    $3, %rax                    // rax = n%4
    testq   %rax, %rax
    jz      .L_upd_done
.L_upd_scalar:
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmovsd  (%rbx, %rcx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx, %rcx, 8)
    incq    %rcx
    decq    %rax
    jnz     .L_upd_scalar

.L_upd_done:
    incq    %rdi                        // i++

.L_outer_cond:
    cmpq    %r12, %rdi
    jl      .L_outer_loop

    // ------------------------------------------------------------------
    // Restore registers and return
    // ------------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .cfi_endproc
.size atax, .-atax
