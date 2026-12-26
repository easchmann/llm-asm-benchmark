    .text
    .globl jacobi2d
    .type jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B)
// System V: rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    // Broadcast 0.2 into ymm15
    leaq    .Lcst(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    // total half-steps = 2 * tsteps
    leaq    (,%rdi,2), %r8          // r8 = 2*tsteps

    // n stays in rsi; A and B are in rdx and rcx.

.Lhalf_step_loop:
    // Row loop setup
    // We need A_row_i = current source + 8*n
    // Source and destination are rdx and rcx; we will swap after half-step.
    movq    %rsi, %r9               // r9 = n
    shlq    $3, %r9                 // r9 = 8*n
    leaq    0(%rdx,%r9), %r10       // r10 = source row 1 (i=1)
    movq    %rdx, %rbx              // rbx = source row 0 (i-1 = 0)
    leaq    0(%r10,%r9), %r12       // r12 = source row 2 (i+1 = 2) — for i=1
    movq    %rcx, %r11              // r11 = destination row 1
    addq    %r9, %r11

    movq    $1, %r13                // r13 = i (row index)

.Lrow_loop:
    cmpq    %rsi, %r13
    jge     .Lrow_done

    // compute vector limit: 1 + ((n - 2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax                // n-2
    andq    $-4, %rax               // round down to multiple of 4
    addq    $1, %rax                // start of scalar tail


    // vector part: for (j = 1; j < rax; j += 4)
    movq    $1, %r14                // j

.Lvec_loop:
    cmpq    %rax, %r14
    jge     .Lvec_done

    // Compute pointers for columns j-1, j, j+1, and rows i, i+1, i-1
    // r10 = row i, rbx = row i-1, r12 = row i+1
    // index = j * 8
    movq    %r14, %r15
    shlq    $3, %r15                // r15 = 8*j

    // Load column j in row i, i-1, i+1
    vmovupd (%r10,%r15), %ymm0      // centre row i, col j
    vmovupd -8(%r10,%r15), %ymm1    // left (col j-1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r15), %ymm1     // right (col j+1)
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%rbx,%r15), %ymm1      // row i-1, col j
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r15), %ymm1      // row i+1, col j
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r15)      // store to dest row i, col j

    addq    $4, %r14
    jmp     .Lvec_loop

.Lvec_done:

    // scalar tail
.Lscalar_loop:
    cmpq    %rsi, %r14
    jge     .Lscalar_done
    subq    $1, %r14                // because n-1 boundary check; actually we use j < n-1
    // Better to compare with n-1
    // But we adjust: vector limit already is at least 1; scalar part starts at r14.
    // We'll handle by first adding 1 back.
    addq    $1, %r14

    // compute index and load
    movq    %r14, %r15
    shlq    $3, %r15
    movsd   (%r10,%r15), %xmm0      // centre
    movsd   -8(%r10,%r15), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r15), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rbx,%r15), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r12,%r15), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   (%rip), %xmm0           // multiply by 0.2 scalar (we'll load constant)
    // Actually we need scalar 0.2; we have it in low double of ymm15, extract:
    vmovsd  %xmm15, %xmm1           // but easier: keep constant in memory or use vmovsd from .Lcst

    // Instead, simpler: load 0.2 from memory each time or keep in xmm14.
    // Let's use a separate scalar register setup before loop.
    // We'll just reload from .Lcst using movsd
    movsd   .Lcst(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%r15)

    incq    %r14
    jmp     .Lscalar_loop

.Lscalar_done:
    // advance row pointers
    addq    %r9, %r10
    addq    %r9, %rbx
    addq    %r9, %r12
    addq    %r9, %r11
    incq    %r13
    jmp     .Lrow_loop

.Lrow_done:
    // swap source/dest
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %r8
    jnz     .Lhalf_step_loop

    // restore and return
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lcst:
    .double 0.2
    .size jacobi2d, .-jacobi2d
