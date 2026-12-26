    .section .text
    .globl scal
    .type scal, @function
scal:
    # Arguments (System V ABI):
    # %rdi = n (long)
    # %xmm0 = a (double)
    # %rsi = x (double *)

    # Check if n <= 0 (defensive; spec says n >= 1)
    testq   %rdi, %rdi
    jle     .Ldone

    # Sets %ymm1 to [a, a, a, a] (broadcast)
    vbroadcastsd %xmm0, %ymm1

    # Compute alignment of x (mod 32)
    movq    %rsi, %rcx
    andq    $0x1F, %rcx         # rcx = (uintptr_t)x % 32
    jz      .Laligned32         # If 0, x is 32-byte aligned

    # Check 16-byte alignment
    andq    $0x0F, %rcx
    jz      .Lhead16_aligned

    # x is NOT 16-byte aligned (bytes % 16 != 0).
    # Multiply x[0] by a scalar.
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jz      .Ldone
    
    # Now x is 16-byte aligned. Check if 32-byte aligned.
    movq    %rsi, %rcx
    andq    $0x1F, %rcx
    jz      .Laligned32

.Lhead16_aligned:
    # x is 16-byte aligned but not 32-byte aligned.
    # We need to advance 16 bytes (2 doubles) to reach 32-byte alignment.
    
    # Check if we have enough elements (n >= 2)
    cmpq    $2, %rdi
    jb      .Ltail_scalar       # n < 2, handle remaining in scalar tail

    # Multiply 2 doubles using SSE2 (unaligned load/store is safe here)
    movupd  (%rsi), %xmm2
    mulpd   %xmm0, %xmm2
    movupd  %xmm2, (%rsi)

    addq    $16, %rsi
    subq    $2, %rdi
    jz      .Ldone

.Laligned32:
    # x is now 32-byte aligned (or was aligned at entry).
    
    # Check if we have at least 4 elements for AVX
    cmpq    $4, %rdi
    jb      .Ltail_scalar

    # Main AVX Loop: Process 4 doubles per iteration
.Lloop_avx:
    vmovapd (%rsi), %ymm2       # Load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2 # Multiply
    vmovapd %ymm2, (%rsi)       # Store
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lloop_avx
    
.Ltail_scalar:
    # Process remaining elements (0 to 3)
    testq   %rdi, %rdi
    jz      .Ldone

.Lloop_scalar:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop_scalar

.Ldone:
    ret
