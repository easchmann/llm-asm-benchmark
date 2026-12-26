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
    jnz     .Lscalar_loop        # if not 32-byte aligned, use scalar

    # Vectorized loop with AVX (8 doubles per iteration)
    mov     %rdi, %rcx
    shr     $3, %rcx             # n/8 iterations
    jz      .Ltail               # if < 8 elements, go to tail

    vbroadcastsd %xmm0, %ymm0    # ymm0 = [a, a, a, a]
.Lvector_loop:
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    add     $32, %rsi
    dec     %rcx
    jnz     .Lvector_loop

    # Handle remaining elements
.Ltail:
    mov     %rdi, %rcx
    and     $7, %rcx             # n % 8
    jz      .Ldone

.Lscalar_loop:                    # process remaining elements (0-7)
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                   # clear upper YMM bits
    ret
