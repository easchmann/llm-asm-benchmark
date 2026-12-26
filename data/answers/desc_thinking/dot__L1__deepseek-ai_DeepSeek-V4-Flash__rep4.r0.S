.globl dot
.text

dot:
    xorpd   %xmm0, %xmm0          # s = 0.0
    test    %rdi, %rdi
    jle     .Ldone                 # if n <= 0, return 0

    # Try to use AVX2 unless we have small n
    cmp     $4, %rdi
    jl      .Lscalar

    # Check alignment (optional, but we'll cheaply ignore: we'll do unaligned)
    vxorpd  %ymm1, %ymm1, %ymm1   # vector accumulator = 0
    xor     %rax, %rax             # i = 0

    # Main AVX2 loop processing 4 doubles per iteration
.Lloop_avx:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %rax
    cmp     %rdi, %rax
    jl      .Lloop_avx

    # Reduce the vector to scalar
    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $0, %ymm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Handle remainder (if any)
    mov     %rdi, %rcx
    and     $-4, %rcx              # already processed 4*n full
    cmp     %rdi, %rcx
    je      .Ldone

    mov     %rcx, %rax
    jmp     .Lscalar_remain

.Lscalar:
    xor     %rax, %rax

.Lscalar_remain:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_remain

.Ldone:
    ret
