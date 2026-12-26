.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved registers
    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Compute interior element count: n_minus_2 = n - 2
    subq    $2, %r14

    # Compute vector loop count (rbx) and scalar remainder (rbp)
    movq    %r14, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                # rax = (n-2)/4, rdx = (n-2)%4
    movq    %rax, %rbx          # vector iteration count
    movq    %rdx, %rbp          # scalar remainder count

    # Load constant 1.0/3.0 into ymm0 (broadcast to 4 lanes)
    vmovapd .Lone_third(%rip), %ymm0

.Louter:
    # ============================================================
    # Loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i=1..n-2
    # ============================================================
    xorq    %rax, %rax          # byte offset = 0
    movq    %rbx, %rcx          # vector loop counter
    testq   %rcx, %rcx
    jz      .Lrem_B

.Lvec_B:
    # Load A[i-1], A[i], A[i+1] for 4 consecutive i values
    vmovupd (%r12,%rax), %ymm1          # A[base + 0..3]   -> i-1
    vmovupd 8(%r12,%rax), %ymm2         # A[base + 1..4]   -> i
    vmovupd 16(%r12,%rax), %ymm3        # A[base + 2..5]   -> i+1

    # Compute (A[i-1] + A[i] + A[i+1]) / 3 using FMA
    vmulpd  %ymm0, %ymm1, %ymm4         # ymm4 = A[i-1] / 3
    vfmadd231pd %ymm0, %ymm2, %ymm4     # ymm4 += A[i] / 3
    vfmadd231pd %ymm0, %ymm3, %ymm4     # ymm4 += A[i+1] / 3

    # Store to B[i] (offset 1 element = 8 bytes from base)
    vmovupd %ymm4, 8(%r13,%rax)

    addq    $32, %rax           # advance by 4 doubles (32 bytes)
    decq    %rcx
    jnz     .Lvec_B

.Lrem_B:
    # Scalar remainder loop for B
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lloop2

.Lrem_loop_B:
    vmovsd  (%r12,%rax), %xmm1
    vmovsd  8(%r12,%rax), %xmm2
    vmovsd  16(%r12,%rax), %xmm3

    vmulsd  %xmm0, %xmm1, %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm4
    vfmadd231sd %xmm0, %xmm3, %xmm4

    vmovsd  %xmm4, 8(%r13,%rax)

    addq    $8, %rax
    decq    %rcx
    jnz     .Lrem_loop_B

    # ============================================================
    # Loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i=1..n-2
    # ============================================================
.Lloop2:
    xorq    %rax, %rax
    movq    %rbx, %rcx
    testq   %rcx, %rcx
    jz      .Lrem_A

.Lvec_A:
    vmovupd (%r13,%rax), %ymm1
    vmovupd 8(%r13,%rax), %ymm2
    vmovupd 16(%r13,%rax), %ymm3

    vmulpd  %ymm0, %ymm1, %ymm4
    vfmadd231pd %ymm0, %ymm2, %ymm4
    vfmadd231pd %ymm0, %ymm3, %ymm4

    vmovupd %ymm4, 8(%r12,%rax)

    addq    $32, %rax
    decq    %rcx
    jnz     .Lvec_A

.Lrem_A:
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lnext_step

.Lrem_loop_A:
    vmovsd  (%r13,%rax), %xmm1
    vmovsd  8(%r13,%rax), %xmm2
    vmovsd  16(%r13,%rax), %xmm3

    vmulsd  %xmm0, %xmm1, %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm4
    vfmadd231sd %xmm0, %xmm3, %xmm4

    vmovsd  %xmm4, 8(%r12,%rax)

    addq    $8, %rax
    decq    %rcx
    jnz     .Lrem_loop_A

.Lnext_step:
    decq    %r15
    jnz     .Louter

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 32
.Lone_third:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

.size jacobi1d, .-jacobi1d
