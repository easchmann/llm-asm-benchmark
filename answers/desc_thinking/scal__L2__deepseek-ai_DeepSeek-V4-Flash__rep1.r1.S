.globl scal
.text

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

scal:
    test    %rdi, %rdi
    jle     .Ldone               # if n <= 0, return

    # Check alignment for potential SIMD
    mov     %rsi, %rax
    and     $31, %rax            # 32-byte alignment for AVX
    jnz     .Lscalar_all         # if not 32-byte aligned, scalar for all

    # Vectorized loop with AVX (8 doubles per iteration)
    mov     %rdi, %rcx
    shr     $3, %rcx             # n/8 iterations
    jz      .Ltail               # if < 8 elements, go to tail

    vbroadcastsd %xmm0, %ymm0    # ymm0 = [a, a, a, a]
    xor     %rax, %rax           # rax = 0 (index)
.Lvector_loop:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    add     $8, %rax             # advance index by 8 doubles
    dec     %rcx
    jnz     .Lvector_loop

    # Handle remaining elements
.Ltail:
    mov     %rdi, %rcx
    and     $7, %rcx             # n % 8
    jz      .Ldone

    # Use index-based addressing here too
    xor     %rdx, %rdx           # rdx = 0
.Lscalar_loop:
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rdx,8)
    inc     %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                   # clear upper YMM bits
    ret

# Scalar fallback for unaligned pointer (process all elements)
.Lscalar_all:
    mov     %rdi, %rcx
    xor     %rdx, %rdx
.Lscalar_all_loop:
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rdx,8)
    inc     %rdx
    dec     %rcx
    jnz     .Lscalar_all_loop
    ret
