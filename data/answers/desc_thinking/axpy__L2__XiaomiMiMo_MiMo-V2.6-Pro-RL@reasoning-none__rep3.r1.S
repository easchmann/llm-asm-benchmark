    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi : long n
    #   xmm0: double a
    #   rsi : const double *x
    #   rdx : double *y

    # -- Prologue --
    vzeroupper

    # Start with element 0
    xorq    %rcx, %rcx

    # Check if n >= 8 (AVX2 4-way unrolled vector loop)
    cmpq    $8, %rdi
    jl      .Ltail

    # -- Broadcast 'a' to all 4 elements of a YMM register --
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vshufpd $0, %ymm0, %ymm0, %ymm0
    
    # Compute the limit for the unrolled loop: n - 8
    # We process 2 vectors of 4 elements per iteration (8 total).
    movq    %rdi, %r8
    subq    $8, %r8 

.Lloop_vec_8:
    # --- First 4 elements (indices rcx + 0..3) ---
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx, %rcx, 8)

    # --- Next 4 elements (indices rcx + 4..7) ---
    vmovupd 32(%rsi, %rcx, 8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd 32(%rdx, %rcx, 8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmovupd %ymm4, 32(%rdx, %rcx, 8)

    addq    $8, %rcx
    cmpq    %rcx, %r8
    jge     .Lloop_vec_8

    # Clear upper YMM state before scalar/SSE code
    vzeroupper

.Ltail:
    # --- Handle remaining elements (n - rcx) ---
    # Check if we can do 4 more with VEX (AVX 256-bit)
    movq    %rcx, %r8
    addq    $4, %r8
    cmpq    %r8, %rdi
    jl      .Ltail_scalar

    # --- Vector Loop (4 elements at a time) ---
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vshufpd $0, %ymm0, %ymm0, %ymm0

.Lloop_vec_4:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    addq    $4, %rcx
    cmpq    %rcx, %rdi
    jge     .Lloop_vec_4

    # Clear upper YMM state again
    vzeroupper

.Ltail_scalar:
    # --- Scalar Loop (1 element at a time) ---
    # xmm0 still holds 'a' (lower 64 bits)
    cmpq    %rcx, %rdi
    je      .Ldone

.Lloop_scalar:
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vfmadd132sd %xmm0, %xmm2, %xmm1 # Well, fma is allowed but let's use cmul/cadd
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx, %rcx, 8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx, %rcx, 8)
    
    addq    $1, %rcx
    cmpq    %rcx, %rdi
    jne     .Lloop_scalar

.Ldone:
    ret
    .size axpy, .-axpy
