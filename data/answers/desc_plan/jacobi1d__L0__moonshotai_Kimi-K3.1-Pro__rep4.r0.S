    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Return without accessing the arrays for out-of-contract sizes
    # that would also make the original loops empty.
    cmpq    $3, %rsi
    jl      .Lreturn
    testq   %rdi, %rdi
    jle     .Lreturn

    # R11 = 8 * (n - 2), the number of interior bytes.
    leaq    -2(%rsi), %r11
    shlq    $3, %r11

    # YMM3/XMM3 contains 3.0 in every lane.
    vbroadcastsd .LC_three(%rip), %ymm3

.Ltime_loop:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0.
    leaq    8(%rdx), %r8             # R8  = &A[1]
    leaq    8(%rcx), %r9             # R9  = &B[1]
    leaq    (%r9,%r11), %r10         # R10 = &B[n-1], store end

.Lb_vector_loop:
    movq    %r10, %rax
    subq    %r9, %rax
    cmpq    $32, %rax
    jb      .Lb_scalar_tail

    vmovupd -8(%r8), %ymm0           # A[i-1] ... A[i+2]
    vmovupd (%r8), %ymm1             # A[i]   ... A[i+3]
    vmovupd 8(%r8), %ymm2            # A[i+1] ... A[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    jmp     .Lb_vector_loop

.Lb_scalar_tail:
    cmpq    %r10, %r9
    je      .Lstart_a_pass

    vmovsd  -8(%r8), %xmm0
    vmovsd  (%r8), %xmm1
    vmovsd  8(%r8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    jmp     .Lb_scalar_tail

.Lstart_a_pass:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0.
    leaq    8(%rcx), %r8             # R8  = &B[1]
    leaq    8(%rdx), %r9             # R9  = &A[1]
    leaq    (%r9,%r11), %r10         # R10 = &A[n-1], store end

.La_vector_loop:
    movq    %r10, %rax
    subq    %r9, %rax
    cmpq    $32, %rax
    jb      .La_scalar_tail

    vmovupd -8(%r8), %ymm0           # B[i-1] ... B[i+2]
    vmovupd (%r8), %ymm1             # B[i]   ... B[i+3]
    vmovupd 8(%r8), %ymm2            # B[i+1] ... B[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    jmp     .La_vector_loop

.La_scalar_tail:
    cmpq    %r10, %r9
    je      .Lnext_time_step

    vmovsd  -8(%r8), %xmm0
    vmovsd  (%r8), %xmm1
    vmovsd  8(%r8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    jmp     .La_scalar_tail

.Lnext_time_step:
    decq    %rdi
    jne     .Ltime_loop

.Lreturn:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
