    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    # Save arguments
    mov    %rdi, %r12      # tsteps
    mov    %rsi, %r13      # n
    mov    %rdx, %r14      # A
    mov    %rcx, %r15      # B

    # Compute vector count and scalar tail
    mov    %r13, %rax
    sub    $2, %rax          # n - 2 (number of interior points)
    mov    %rax, %rbx
    shr    $2, %rbx          # num_vec = (n-2) / 4
    and    $3, %rax          # tail = (n-2) % 4
    mov    %rax, %r11        # preserve tail for second sweep

    # Load constant 3.0 for division
    movabs $0x4008000000000000, %rax
    movq   %rax, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm8

    test   %r12, %r12
    jle    .done

.outer_loop:
    # ==== First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ====
    mov    %r14, %r9            # read ptr: A + 0  (A[i-1] when i=1)
    lea    8(%r15), %r10        # write ptr: B + 8 (B[i] when i=1)

    mov    %rbx, %rax
    jz     .fs_scalar

.fs_vec:
    vlddqu  (%r9),   %ymm0      # A[i-1], A[i], A[i+1], A[i+2]
    vlddqu  8(%r9),  %ymm1      # A[i],   A[i+1], A[i+2], A[i+3]
    vlddqu  16(%r9), %ymm2      # A[i+1], A[i+2], A[i+3], A[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm8, %ymm0, %ymm0
    vmovdqu %ymm0, (%r10)
    add     $32, %r9
    add     $32, %r10
    dec     %rax
    jnz     .fs_vec

.fs_scalar:
    mov    %r11, %rax
    jz     .ss_setup

.fs_scalar_loop:
    movsd  (%r9),   %xmm0
    movsd  8(%r9),  %xmm1
    addsd  %xmm1, %xmm0
    movsd  16(%r9), %xmm1
    addsd  %xmm1, %xmm0
    divsd  8(%rsp), %xmm0
    movsd  %xmm0, (%r10)
    add    $8, %r9
    add    $8, %r10
    dec    %rax
    jnz    .fs_scalar_loop

    # ==== Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ====
.ss_setup:
    mov    %r15, %r9            # read ptr: B + 0  (B[i-1] when i=1)
    lea    8(%r14), %r10        # write ptr: A + 8 (A[i] when i=1)

    mov    %rbx, %rax
    jz     .ss_scalar

.ss_vec:
    vlddqu  (%r9),   %ymm0
    vlddqu  8(%r9),  %ymm1
    vlddqu  16(%r9), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm8, %ymm0, %ymm0
    vmovdqu %ymm0, (%r10)
    add     $32, %r9
    add     $32, %r10
    dec     %rax
    jnz     .ss_vec

.ss_scalar:
    mov    %r11, %rax
    jz     .outer_dec

.ss_scalar_loop:
    movsd  (%r9),   %xmm0
    movsd  8(%r9),  %xmm1
    addsd  %xmm1, %xmm0
    movsd  16(%r9), %xmm1
    addsd  %xmm1, %xmm0
    divsd  8(%rsp), %xmm0
    movsd  %xmm0, (%r10)
    add    $8, %r9
    add    $8, %r10
    dec    %rax
    jnz    .ss_scalar_loop

.outer_dec:
    dec    %r12
    jnz    .outer_loop

.done:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size jacobi1d, .-jacobi1d
