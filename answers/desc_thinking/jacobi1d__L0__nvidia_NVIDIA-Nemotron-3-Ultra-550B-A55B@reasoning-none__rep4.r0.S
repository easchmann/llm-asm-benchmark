.text
.global jacobi1d
.type jacobi1d, @function
.align 16

jacobi1d:
    # RDI = tsteps
    # RSI = n
    # RDX = A (double *)
    # RCX = B (double *)

    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Broadcast 1/3.0 to a YMM register
    vmovss  .LC0(%rip), %xmm0
    vbroadcastss %xmm0, %ymm0

    testq   %r15, %r15
    jle     .Lend

.Ltime_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
    # We need 3 doubles before the first valid A element
    leaq    -24(%r12), %rdi       # RDI = A - 3 (points to A[-3])
    leaq    8(%r13), %rsi         # RSI = B + 1 (points to B[1])
    movq    %r14, %rax
    subq    $2, %rax              # RAX = n - 2  (iteration count)

    testq   %rax, %rax
    jle     .Lskip_B_update

.Lvec_B_loop:
    # Load A[i-1], A[i], A[i+1] for 4 consecutive i values
    # RDI points to A[i-4] initially
    vmovupd (%rdi), %ymm1         # A[i-4] .. A[i-1]
    vmovupd 32(%rdi), %ymm2       # A[i] .. A[i+3]
    vmovupd 64(%rdi), %ymm3       # A[i+4] .. A[i+7]

    # sum1 = A[i-1] + A[i] + A[i+1]
    vaddpd  %ymm2, %ymm1, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4

    vmulpd  %ymm0, %ymm4, %ymm4   # multiply by 1/3
    vmovupd %ymm4, (%rsi)         # store to B[i] .. B[i+3]

    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rax
    jg      .Lvec_B_loop

    # Remainder loop for n not multiple of 4
    cmpq    $0, %rax
    je      .Lskip_B_update
    negq    %rax                  # RAX = remaining elements (1, 2, or 3)

.Lrem_B_loop:
    vmovsd  24(%rdi), %xmm1       # A[i-1]
    vmovsd  32(%rdi), %xmm2       # A[i]
    vmovsd  40(%rdi), %xmm3       # A[i+1]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lrem_B_loop

.Lskip_B_update:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
    leaq    -24(%r13), %rdi       # RDI = B - 3
    leaq    8(%r12), %rsi         # RSI = A + 1
    movq    %r14, %rax
    subq    $2, %rax              # RAX = n - 2

    testq   %rax, %rax
    jle     .Lskip_A_update

.Lvec_A_loop:
    vmovupd (%rdi), %ymm1
    vmovupd 32(%rdi), %ymm2
    vmovupd 64(%rdi), %ymm3

    vaddpd  %ymm2, %ymm1, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4

    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi)

    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rax
    jg      .Lvec_A_loop

    cmpq    $0, %rax
    je      .Lskip_A_update
    negq    %rax

.Lrem_A_loop:
    vmovsd  24(%rdi), %xmm1
    vmovsd  32(%rdi), %xmm2
    vmovsd  40(%rdi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lrem_A_loop

.Lskip_A_update:
    decq    %r15
    jne     .Ltime_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.LC0:
    .long 0x3eaaaaab          # float representation of 1.0/3.0
